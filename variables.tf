variable "hcloud_token" {
  description = "Hetzner Cloud API Token"
  type        = string
  sensitive   = true
}

variable "location" {
  description = "Datacenter location (e.g., nbg1, fsn1, hel1, ash)"
  type        = string
  default     = "nbg1"
}

variable "server_type" {
  description = "Server type (e.g., cx11, cpx11, cx21)"
  type        = string
  default     = "cx11"
}

variable "os_image" {
  description = "Operating System Image"
  type        = string
  default     = "ubuntu-22.04"
}

variable "server_name" {
  description = "Name of the server"
  type        = string
  default     = "vpn-server"
}

variable "netbird_setup_key" {
  description = "Netbird Setup Key"
  type        = string
  sensitive   = true
}

variable "ssh_key_path" {
  description = "Path to the SSH public key file (used for Hetzner server auth)"
  type        = string
}

variable "ssh_private_key_path" {
  description = "Path to the SSH private key file (used for destroy-time SSH to run netbird down)"
  type        = string
}

variable "netbird_api_token" {
  description = "NetBird API Token for configuring routes"
  type        = string
  sensitive   = true
}

variable "netbird_distribution_groups" {
  description = "NetBird group IDs that should use this exit node (comma-separated)"
  type        = string
  default     = ""
}
