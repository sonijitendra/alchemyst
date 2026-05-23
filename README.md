# III Distributed Inference — GCP Deployment

> **DevOps Internship Assignment — Alchemyst AI (May 2026)**
>
> Deploy the [iii quickstart](https://iii.dev/docs/quickstart) workers across
> multiple GCP VMs in a private subnet, wire them via internal RPC, and expose
> model inference through a JSON HTTP API.

---

## Architecture

```
                         ┌──────────────────────────────────────────────────────────┐
                         │                GCP VPC: iii-vpc                          │
                         │           Subnet: 10.0.1.0/24 (private)                 │
                         │                                                          │
  ┌────────┐   HTTP      │  ┌───────────────────┐         ┌──────────────────────┐  │
  │  User  │────────────►│  │  API Gateway VM    │  RPC    │  Router Worker VM    │  │
  │(curl)  │   :8000     │  │  (e2-small)        │────────►│  (e2-small)          │  │
  └────────┘             │  │  10.0.1.2 (pub)    │  :8002  │  10.0.1.4 (private)  │  │
                         │  │                    │         │                      │  │
                         │  │  FastAPI gateway    │         │  FastAPI router       │  │
                         │  │  uvicorn :8000      │         │  uvicorn :8002        │  │
                         │  └───────────────────┘         └──────────┬───────────┘  │
                         │                                            │              │
                         │                                     RPC   │ :8001         │
                         │                                            ▼              │
                         │                                ┌──────────────────────┐  │
                         │                                │  Inference Worker VM │  │
                         │                                │  (e2-medium)         │  │
                         │                                │  10.0.1.3 (private)  │  │
                         │                                │                      │  │
                         │                                │  FastAPI + SLM       │  │
                         │                                │  uvicorn :8001       │  │
                         │                                └──────────────────────┘  │
                         │                                                          │
                         │  ┌──────────────┐                                        │
                         │  │  Cloud NAT   │  (outbound internet for apt/pip)       │
                         │  └──────────────┘                                        │
                         └──────────────────────────────────────────────────────────┘
```

### Component Summary

| Component | VM Name | Machine Type | IP | Port | Role |
|---|---|---|---|---|---|
| **API Gateway** | `iii-api-gateway` | e2-small | Public + Internal | 8000 | Receives HTTP requests, forwards to worker mesh |
| **Router Worker** | `iii-worker-router` | e2-small | Internal only | 8002 | Fans out requests to inference worker via RPC |
| **Inference Worker** | `iii-worker-inference` | e2-medium | Internal only | 8001 | Hosts SLM, runs inference, returns completions |

### Network Design

- **VPC** with a single private subnet (`10.0.1.0/24`)
- **Cloud NAT** for outbound internet (package installs) — no inbound
- **Only the API gateway** has a public IP (firewall-restricted to ports 80, 443, 8000)
- **Workers** are internal-only — unreachable from the public internet
- **Internal firewall** allows all TCP/UDP/ICMP within the subnet

---

## Repository Structure

```
.
├── README.md                          # This file
├── terraform/
│   ├── main.tf                        # Provider config
│   ├── variables.tf                   # Input variables
│   ├── network.tf                     # VPC, subnet, NAT, firewall rules
│   ├── compute.tf                     # VM instances (3 VMs)
│   ├── outputs.tf                     # Terraform outputs (IPs, SSH commands)
│   └── terraform.tfvars.example       # Example variable values
├── app/
│   ├── api_gateway.py                 # FastAPI gateway service
│   ├── worker_inference.py            # Python inference worker (SLM)
│   ├── worker_router.py               # Python router worker (fan-out)
│   └── requirements.txt               # Python dependencies
├── systemd/
│   ├── iii-api-gateway.service        # systemd unit for gateway
│   ├── iii-worker-inference.service   # systemd unit for inference
│   └── iii-worker-router.service      # systemd unit for router
├── scripts/
│   ├── deploy-all.sh                  # Master deployment script
│   ├── deploy-gateway.sh              # Deploy gateway VM
│   ├── deploy-inference.sh            # Deploy inference VM
│   ├── deploy-router.sh               # Deploy router VM
│   └── teardown.sh                    # Destroy all resources
└── .gitignore
```

---

## Prerequisites

1. **GCP Account** with billing enabled ([free tier gives $300 credit](https://cloud.google.com/free))
2. **gcloud CLI** installed and authenticated:
   ```bash
   gcloud auth login
   gcloud config set project YOUR_PROJECT_ID
   ```
3. **Terraform** >= 1.5.0 installed:
   ```bash
   # macOS
   brew install terraform
   # Ubuntu
   sudo apt-get install -y terraform
   ```
4. **SSH key pair** at `~/.ssh/id_rsa` and `~/.ssh/id_rsa.pub`

---

## Quick Start

### 1. Provision Infrastructure

```bash
cd terraform

# Create your tfvars file from the example
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars and set your project_id

terraform init
terraform plan
terraform apply
```

Terraform will create:
- 1 VPC with a private subnet
- 3 VM instances (gateway, inference, router)
- Cloud NAT for outbound connectivity
- Firewall rules (internal, SSH, HTTP)

### 2. Deploy Application

```bash
# From project root
chmod +x scripts/*.sh
./scripts/deploy-all.sh
```

This will:
1. Read VM IPs from Terraform output
2. Copy app code + systemd units to each VM via `gcloud compute scp`
3. Install Python dependencies in a virtualenv
4. Configure and start systemd services

### 3. Test the API

```bash
# Get the gateway IP
export GATEWAY_IP=$(cd terraform && terraform output -raw api_gateway_public_ip)

# Health check
curl http://${GATEWAY_IP}:8000/health

# Run inference
curl -X POST http://${GATEWAY_IP}:8000/v1/inference \
  -H "Content-Type: application/json" \
  -d '{
    "prompt": "Explain distributed systems in one sentence",
    "max_tokens": 64,
    "temperature": 0.7
  }'
```

### 4. Teardown

```bash
./scripts/teardown.sh
# or directly:
cd terraform && terraform destroy
```

---

## API Reference

### `GET /health`

Returns health status of all workers.

```bash
curl http://<GATEWAY_IP>:8000/health
```

**Response:**
```json
{
  "status": "ok",
  "timestamp": "2026-05-23T17:00:00.000000",
  "workers": {
    "inference": "healthy",
    "router": "healthy"
  }
}
```

### `POST /v1/inference`

Run inference through the worker mesh.

```bash
curl -X POST http://<GATEWAY_IP>:8000/v1/inference \
  -H "Content-Type: application/json" \
  -d '{
    "prompt": "What is Terraform?",
    "max_tokens": 128,
    "temperature": 0.7
  }'
```

**Request Body:**
| Field | Type | Default | Description |
|---|---|---|---|
| `prompt` | string | *required* | The input text prompt |
| `max_tokens` | int | 128 | Maximum tokens to generate |
| `temperature` | float | 0.7 | Sampling temperature (0.0-1.0) |

**Response:**
```json
{
  "request_id": "550e8400-e29b-41d4-a716-446655440000",
  "prompt": "What is Terraform?",
  "completion": "Terraform is an infrastructure-as-code tool...",
  "model": "tinyllama-1.1b-chat",
  "tokens_used": 45,
  "latency_ms": 234.56
}
```

### `GET /docs`

Interactive Swagger UI at `http://<GATEWAY_IP>:8000/docs`.

---

## Production Hardening Notes

### What's Already Done

- **Private networking**: Workers have no public IPs — only the gateway is internet-facing
- **systemd hardening**: `NoNewPrivileges`, `ProtectSystem=strict`, `ProtectHome=read-only`, `PrivateTmp`
- **Automatic restarts**: `Restart=on-failure` with rate limiting (`StartLimitBurst=3`)
- **Least privilege**: Services run as unprivileged `deploy` user
- **Cloud NAT**: Outbound-only internet for private VMs (no inbound exposure)

### What You'd Add for Production

| Area | Improvement |
|---|---|
| **TLS** | Terminate HTTPS at the gateway with Let's Encrypt (certbot) or a GCP HTTPS Load Balancer |
| **Auth** | Add API key validation or OAuth2/JWT middleware to the gateway |
| **Logging** | Ship structured logs to Cloud Logging (`google-cloud-logging` Python SDK) |
| **Monitoring** | Prometheus `/metrics` endpoint + Grafana dashboard, or Cloud Monitoring |
| **Rate Limiting** | Add `slowapi` rate limiting to the FastAPI gateway |
| **Health Probes** | GCP health checks on the managed instance group for auto-healing |
| **Secrets** | Use GCP Secret Manager instead of environment files |
| **Firewall** | Restrict SSH access to a bastion host or VPN CIDR instead of `0.0.0.0/0` |
| **Disk Encryption** | Enable CMEK (Customer-Managed Encryption Keys) on boot disks |
| **Backup** | Snapshot boot disks on a schedule via GCP disk snapshots |

---

## Scaling Discussion: Handling 100x Larger Models

If the model grows from a ~1B parameter SLM to a ~100B+ parameter LLM, the architecture needs fundamental changes:

### Compute

- **GPU instances**: Switch from `e2-medium` to `g2-standard-*` or `a2-highgpu-*` with NVIDIA A100/L4 GPUs
- **Model sharding**: Use tensor parallelism (e.g., vLLM, TensorRT-LLM) to split the model across multiple GPUs
- **Dedicated inference servers**: Replace the simple FastAPI worker with a purpose-built serving framework like vLLM, TGI, or Triton Inference Server

### Networking

- **Internal Load Balancer**: Place an ILB in front of multiple inference replicas for horizontal scaling
- **gRPC**: Replace HTTP/JSON RPC with gRPC + protobuf for lower serialization overhead and streaming
- **Shared VPC**: If the team grows, use a Shared VPC with separate service projects

### Orchestration

- **Managed Instance Groups (MIGs)**: Auto-scale inference workers based on GPU utilization or request queue depth
- **GKE (Kubernetes)**: At 100x scale, container orchestration becomes worthwhile for scheduling, GPU sharing, and rolling deployments
- **Spot/Preemptible VMs**: Use preemptible GPU instances for batch inference to cut costs by ~60-70%

### Data & Caching

- **Model Registry**: Store model weights in GCS with versioning
- **KV Cache**: Use Memorystore (Redis) for caching frequent prompts/completions
- **Request Queuing**: Add Pub/Sub or Cloud Tasks between gateway and workers to handle burst traffic

### Cost Optimization

| Current (SLM) | At 100x Scale |
|---|---|
| 3 × e2 VMs ≈ $30/month | 10+ GPU VMs ≈ $5,000-50,000/month |
| No GPU needed | A100 80GB @ ~$3/hr each |
| Single region | Multi-region for latency |
| Fixed capacity | Auto-scaling required |

### Migration Path

1. **Phase 1**: Replace simulated inference with actual model loading (vLLM on GPU VM)
2. **Phase 2**: Add an Internal Load Balancer + MIG for auto-scaling inference
3. **Phase 3**: Migrate to GKE with GPU node pools for full container orchestration
4. **Phase 4**: Add Pub/Sub queuing, Redis caching, and multi-region deployment

---

## Curl Examples

```bash
# Store gateway IP
export GW=http://$(cd terraform && terraform output -raw api_gateway_public_ip):8000

# 1. Root endpoint
curl $GW/

# 2. Health check
curl $GW/health | python3 -m json.tool

# 3. Simple inference
curl -s -X POST $GW/v1/inference \
  -H "Content-Type: application/json" \
  -d '{"prompt": "Hello world"}' | python3 -m json.tool

# 4. Inference with parameters
curl -s -X POST $GW/v1/inference \
  -H "Content-Type: application/json" \
  -d '{
    "prompt": "Explain the CAP theorem",
    "max_tokens": 256,
    "temperature": 0.3
  }' | python3 -m json.tool

# 5. Test error handling (empty prompt will still work)
curl -s -X POST $GW/v1/inference \
  -H "Content-Type: application/json" \
  -d '{"prompt": ""}' | python3 -m json.tool

# 6. Interactive API docs
echo "Open in browser: $GW/docs"
```

---

## Design Decisions

| Decision | Rationale |
|---|---|
| **FastAPI over Flask** | Async support, auto-generated OpenAPI docs, Pydantic validation |
| **systemd over Docker** | Simpler for a 3-VM setup; no container runtime overhead; easier debugging |
| **Terraform over gcloud CLI** | Declarative, reproducible, version-controlled infrastructure |
| **Cloud NAT over bastion** | Workers need outbound internet for apt/pip but shouldn't receive inbound traffic |
| **Python for all workers** | The assignment's TS worker is reimplemented in Python for simplicity and uniform deployment |
| **Simulated inference** | Demonstrates the distributed architecture without requiring GPU resources |
| **Separate deploy scripts** | Each VM can be redeployed independently during development |

---

## License

This project is an assignment submission and is not licensed for production use.
