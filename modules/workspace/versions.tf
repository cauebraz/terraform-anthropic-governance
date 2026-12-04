terraform {
  required_version = ">= 1.11.0"

  required_providers {
    anthropic = {
      source  = "anthropics/anthropic"
      version = ">= 0.1.0, < 0.2.0"
    }
  }
}
