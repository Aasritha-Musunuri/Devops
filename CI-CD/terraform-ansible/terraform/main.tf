terraform {
  required_version = ">= 1.5, < 2.0"

  backend "local" {}

  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "4.7.0"
    }
  }
}

provider "docker" {
  host = "unix:///var/run/docker.sock"
}

resource "docker_network" "shipping" {
  name = "shipping-ansible-network"
}

resource "docker_image" "ubuntu" {
  name         = "ubuntu:24.04"
  keep_locally = true
}

variable "application_image" {
  description = "Published shipping application image, tagged with its source commit."
  type        = string
  default     = "ghcr.io/aasritha-musunuri/shipping-k8s:25677f4f134ce76e399be35b20b906e4118fc9a2"
}

resource "docker_image" "application" {
  name         = var.application_image
  keep_locally = true
}

resource "docker_container" "application" {
  name        = "shipping-ansible-app"
  image       = docker_image.application.image_id
  memory      = 256
  memory_swap = 512

  networks_advanced {
    name = docker_network.shipping.name
  }
}

resource "docker_container" "web_host" {
  name        = "shipping-ansible-host"
  image       = docker_image.ubuntu.image_id
  command     = ["sleep", "infinity"]
  memory      = 256
  memory_swap = 512

  networks_advanced {
    name = docker_network.shipping.name
  }

  ports {
    internal = 80
    external = 8086
    ip       = "127.0.0.1"
  }
}

output "configuration_host" {
  description = "Linux container that Ansible will configure."
  value       = docker_container.web_host.name
}
