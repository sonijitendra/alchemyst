"""API Gateway – FastAPI front-door for the iii worker mesh.

Accepts HTTP POST requests with a JSON body, forwards the prompt to
the inference worker over internal RPC, and returns the result as JSON.
"""

import os
import httpx
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel
from datetime import datetime

app = FastAPI(
    title="III Inference API",
    description="Public-facing gateway for distributed SLM inference",
    version="0.1.0",
)

# ── Configuration ──────────────────────────────────────
INFERENCE_WORKER_URL = os.getenv(
    "INFERENCE_WORKER_URL", "http://10.0.1.3:8001"
)
ROUTER_WORKER_URL = os.getenv(
    "ROUTER_WORKER_URL", "http://10.0.1.4:8002"
)


# ── Request / Response Models ──────────────────────────
class InferenceRequest(BaseModel):
    """JSON body for inference requests."""
    prompt: str
    max_tokens: int = 128
    temperature: float = 0.7


class InferenceResponse(BaseModel):
    """JSON body for inference responses."""
    request_id: str
    prompt: str
    completion: str
    model: str
    tokens_used: int
    latency_ms: float


class HealthResponse(BaseModel):
    status: str
    timestamp: str
    workers: dict


# ── Endpoints ──────────────────────────────────────────
@app.get("/health", response_model=HealthResponse)
async def health_check():
    """Health check – pings each internal worker."""
    workers = {}
    for name, url in [("inference", INFERENCE_WORKER_URL), ("router", ROUTER_WORKER_URL)]:
        try:
            async with httpx.AsyncClient(timeout=3.0) as client:
                r = await client.get(f"{url}/health")
                workers[name] = "healthy" if r.status_code == 200 else "unhealthy"
        except Exception:
            workers[name] = "unreachable"

    return HealthResponse(
        status="ok" if all(v == "healthy" for v in workers.values()) else "degraded",
        timestamp=datetime.utcnow().isoformat(),
        workers=workers,
    )


@app.post("/v1/inference", response_model=InferenceResponse)
async def run_inference(req: InferenceRequest):
    """Send a prompt through the worker mesh and return the completion."""
    import time, uuid

    start = time.monotonic()
    request_id = str(uuid.uuid4())

    # Forward to the router worker, which fans out to inference worker
    try:
        async with httpx.AsyncClient(timeout=60.0) as client:
            rpc_payload = {
                "request_id": request_id,
                "prompt": req.prompt,
                "max_tokens": req.max_tokens,
                "temperature": req.temperature,
            }
            r = await client.post(f"{ROUTER_WORKER_URL}/rpc/infer", json=rpc_payload)
            r.raise_for_status()
            result = r.json()
    except httpx.ConnectError:
        raise HTTPException(status_code=503, detail="Worker mesh unreachable")
    except httpx.HTTPStatusError as e:
        raise HTTPException(status_code=502, detail=f"Worker error: {e.response.text}")

    elapsed = (time.monotonic() - start) * 1000

    return InferenceResponse(
        request_id=request_id,
        prompt=req.prompt,
        completion=result.get("completion", ""),
        model=result.get("model", "unknown"),
        tokens_used=result.get("tokens_used", 0),
        latency_ms=round(elapsed, 2),
    )


@app.get("/")
def root():
    return {
        "service": "III Inference API Gateway",
        "version": "0.1.0",
        "docs": "/docs",
    }
