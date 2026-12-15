terraform {
  required_version = "~> 1.12"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  backend "azurerm" {}
}

provider "azurerm" {
  subscription_id                 = var.subscription_id
  resource_provider_registrations = "none"

  features {
    # Required by PaloAltoNetworks/swfw-modules/azurerm//modules/vmss v3.6.1
    # because upgrade_mode is hardcoded to Manual for PAN-OS scale sets.
    virtual_machine_scale_set {
      roll_instances_when_required = false
    }

    resource_group {
      prevent_deletion_if_contains_resources = false
    }
  }
}
