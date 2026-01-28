# Source - https://stackoverflow.com/a
# Posted by Wagner Leonardi, modified by community. See post 'Timeline' for change history
# Retrieved 2026-01-26, License - CC BY-SA 4.0
data "http" "myip" {
  url = "https://ipv4.icanhazip.com"
}

resource "random_id" "server_suffix" {
  byte_length = 4
}

resource "hcloud_ssh_key" "default" {
  name       = "${var.server_name}-ssh-key"
  public_key = file(var.ssh_key_path)
}

resource "hcloud_firewall" "ssh_firewall" {
  name = "${var.server_name}-ssh-firewall"

  rule {
    direction   = "in"
    protocol    = "tcp"
    port        = "22"
    source_ips  = ["${trimspace(data.http.myip.response_body)}/32"]
    description = "Allow SSH from trusted IP"
  }

  rule {
    direction   = "in"
    protocol    = "tcp"
    port        = "1-65535"
    source_ips  = ["${trimspace(data.http.myip.response_body)}/32"]
    description = "Allow all TCP from trusted IP"
  }

  rule {
    direction   = "in"
    protocol    = "udp"
    port        = "1-65535"
    source_ips  = ["${trimspace(data.http.myip.response_body)}/32"]
    description = "Allow all UDP from trusted IP"
  }

  # Allow all outbound traffic (default behavior, but explicit for clarity)
  # This is necessary for the server to connect to internet, download packages,
  # and function as a Netbird exit node
  rule {
    direction       = "out"
    protocol        = "tcp"
    destination_ips = ["0.0.0.0/0", "::/0"]
    description     = "Allow all outbound TCP traffic"
  }

  rule {
    direction       = "out"
    protocol        = "udp"
    destination_ips = ["0.0.0.0/0", "::/0"]
    description     = "Allow all outbound UDP traffic"
  }

  rule {
    direction       = "out"
    protocol        = "icmp"
    destination_ips = ["0.0.0.0/0", "::/0"]
    description     = "Allow all outbound ICMP traffic"
  }
}

resource "hcloud_server" "netbird_exit_node" {
  name         = "${var.server_name}-${random_id.server_suffix.hex}"
  image        = "ubuntu-22.04"
  server_type  = var.server_type
  location     = var.location
  firewall_ids = [hcloud_firewall.ssh_firewall.id]
  ssh_keys     = [hcloud_ssh_key.default.id]
  public_net {
    ipv4_enabled = true
    ipv6_enabled = true
  }

  user_data = templatefile("${path.module}/user-data.sh.tpl", {
    netbird_setup_key           = var.netbird_setup_key
    server_name                 = var.server_name
    server_suffix_hex           = random_id.server_suffix.hex
    netbird_api_token           = var.netbird_api_token
    netbird_distribution_groups = var.netbird_distribution_groups
  })
}

# Run netbird down via SSH before destroying the server. Cloud providers often
# power off VMs immediately on delete, so the in-guest systemd shutdown never runs.
# Connection values are stored in triggers so the destroy provisioner can use only self.
resource "null_resource" "netbird_graceful_destroy" {
  triggers = {
    server_id    = hcloud_server.netbird_exit_node.id
    host         = hcloud_server.netbird_exit_node.ipv4_address
    ssh_private_key_path = var.ssh_private_key_path
  }

  provisioner "remote-exec" {
    when = destroy

    inline = ["netbird down"]

    connection {
      type        = "ssh"
      user        = "root"
      host        = self.triggers.host
      private_key = file(self.triggers.ssh_private_key_path)
      timeout     = "15s"
    }
  }
}

output "server_ip" {
  value = hcloud_server.netbird_exit_node.ipv4_address
}
