locals {
  ssh_key = "${var.ssh_user}:${file(var.ssh_pub_key_path)}"
}

# ── API Gateway VM (public-facing) ──────────────────────
resource "google_compute_instance" "api_gateway" {
  name         = "iii-api-gateway"
  machine_type = "e2-small"
  zone         = var.zone
  tags         = ["api-gateway", "ssh-access"]

  boot_disk {
    initialize_params {
      image = "ubuntu-os-cloud/ubuntu-2204-lts"
      size  = 20
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.private.id

    # Public IP so it can serve as the front door
    access_config {}
  }

  metadata = {
    ssh-keys = local.ssh_key
  }
}

# ── Worker: inference (Python SLM worker) ───────────────
resource "google_compute_instance" "worker_inference" {
  name         = "iii-worker-inference"
  machine_type = "e2-medium"
  zone         = var.zone
  tags         = ["ssh-access"]

  boot_disk {
    initialize_params {
      image = "ubuntu-os-cloud/ubuntu-2204-lts"
      size  = 30
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.private.id
    # No access_config → no public IP
  }

  metadata = {
    ssh-keys = local.ssh_key
  }
}

# ── Worker: router (TypeScript fan-out worker) ──────────
resource "google_compute_instance" "worker_router" {
  name         = "iii-worker-router"
  machine_type = "e2-small"
  zone         = var.zone
  tags         = ["ssh-access"]

  boot_disk {
    initialize_params {
      image = "ubuntu-os-cloud/ubuntu-2204-lts"
      size  = 20
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.private.id
    # No access_config → no public IP
  }

  metadata = {
    ssh-keys = local.ssh_key
  }
}
