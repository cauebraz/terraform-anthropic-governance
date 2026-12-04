locals {
  packages_requested = var.packages != null && length(flatten([for v in values(coalesce(var.packages, {})) : coalesce(v, [])])) > 0
}

resource "anthropic_beta_environment" "this" {
  name                = var.name
  description         = var.description
  metadata            = var.metadata
  deletion_protection = var.deletion_protection

  config = {
    cloud = {
      networking = {
        limited = var.network.mode == "limited" ? {
          allowed_hosts          = var.network.allowed_hosts
          allow_mcp_servers      = var.network.allow_mcp_servers
          allow_package_managers = var.network.allow_package_managers
        } : null
        unrestricted = var.network.mode == "unrestricted" ? {} : null
      }
      packages = local.packages_requested ? {
        type  = "packages"
        apt   = var.packages.apt
        cargo = var.packages.cargo
        gem   = var.packages.gem
        go    = var.packages.go
        npm   = var.packages.npm
        pip   = var.packages.pip
      } : null
    }
    self_hosted = null
  }

  lifecycle {
    precondition {
      condition     = var.network.mode != "unrestricted" || var.allow_unrestricted_network
      error_message = "network.mode = unrestricted lets agent containers reach any host; set allow_unrestricted_network = true to confirm."
    }

    precondition {
      condition     = !local.packages_requested || var.network.mode == "unrestricted" || var.network.allow_package_managers
      error_message = "packages require network.allow_package_managers = true; the API rejects packages without package manager egress."
    }
  }
}

resource "anthropic_beta_vault" "this" {
  count = var.vault == null ? 0 : 1

  display_name        = var.vault.display_name
  metadata            = var.vault.metadata
  deletion_protection = var.deletion_protection
}
