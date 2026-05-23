# ── VPC ────────────────────────────────────────────────
resource "google_compute_network" "vpc" {
  name                    = "iii-vpc"
  auto_create_subnetworks = false
}

# ── Private Subnet ─────────────────────────────────────
resource "google_compute_subnetwork" "private" {
  name          = "iii-private-subnet"
  ip_cidr_range = "10.0.1.0/24"
  region        = var.region
  network       = google_compute_network.vpc.id

  private_ip_google_access = true
}

# ── Cloud NAT (lets private VMs reach the internet for apt/pip) ─
resource "google_compute_router" "router" {
  name    = "iii-router"
  region  = var.region
  network = google_compute_network.vpc.id
}

resource "google_compute_router_nat" "nat" {
  name                               = "iii-nat"
  router                             = google_compute_router.router.name
  region                             = var.region
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "ALL_SUBNETWORKS_ALL_IP_RANGES"
}

# ── Firewall: allow internal traffic within the subnet ──
resource "google_compute_firewall" "allow_internal" {
  name    = "iii-allow-internal"
  network = google_compute_network.vpc.id

  allow {
    protocol = "tcp"
    ports    = ["0-65535"]
  }
  allow {
    protocol = "udp"
    ports    = ["0-65535"]
  }
  allow {
    protocol = "icmp"
  }

  source_ranges = ["10.0.1.0/24"]
}

# ── Firewall: allow SSH from anywhere (for deployment) ──
resource "google_compute_firewall" "allow_ssh" {
  name    = "iii-allow-ssh"
  network = google_compute_network.vpc.id

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["ssh-access"]
}

# ── Firewall: allow HTTP to API gateway only ────────────
resource "google_compute_firewall" "allow_http" {
  name    = "iii-allow-http"
  network = google_compute_network.vpc.id

  allow {
    protocol = "tcp"
    ports    = ["80", "443", "8000"]
  }

  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["api-gateway"]
}
