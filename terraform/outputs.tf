output "api_gateway_public_ip" {
  description = "Public IP of the API gateway VM"
  value       = google_compute_instance.api_gateway.network_interface[0].access_config[0].nat_ip
}

output "api_gateway_internal_ip" {
  description = "Internal IP of the API gateway VM"
  value       = google_compute_instance.api_gateway.network_interface[0].network_ip
}

output "worker_inference_internal_ip" {
  description = "Internal IP of the inference worker VM"
  value       = google_compute_instance.worker_inference.network_interface[0].network_ip
}

output "worker_router_internal_ip" {
  description = "Internal IP of the router worker VM"
  value       = google_compute_instance.worker_router.network_interface[0].network_ip
}

output "ssh_command_gateway" {
  description = "SSH into the API gateway"
  value       = "gcloud compute ssh ${google_compute_instance.api_gateway.name} --zone=${var.zone}"
}
