variable "subscription_id" {
  description = "Azure Connectivity subscription ID where the ALZ Hub VNet and Palo Alto VMSS reside."
  type        = string
  validation {
    condition     = can(regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", var.subscription_id))
    error_message = "subscription_id must be a valid GUID."
  }
}

variable "location" {
  description = "Azure region matching the ALZ Hub VNet (e.g., 'centralus' in lab, 'eastus' in CUNY prod)."
  type        = string
}

variable "environment" {
  description = "Environment label used in resource names (e.g., 'lab', 'dev', 'prod')."
  type        = string
  default     = "lab"
}

variable "app_short_name" {
  description = "Short component prefix for Palo Alto resources."
  type        = string
  default     = "panfw"
}

variable "resource_group_name" {
  description = "Optional override for the NVA resource group name. Defaults to rg-nva-<app>-<location>-<env>."
  type        = string
  default     = null
}

variable "hub_resource_group_name" {
  description = "Name of the existing ALZ Hub resource group containing the Hub VNet."
  type        = string
}

variable "hub_virtual_network_name" {
  description = "Name of the existing ALZ Hub VNet."
  type        = string
}

variable "mgmt_subnet_name" {
  description = "Name of the existing ALZ Hub management subnet for PAN-OS eth0 interfaces."
  type        = string
}

variable "untrust_subnet_name" {
  description = "Name of the existing ALZ Hub untrust subnet for PAN-OS untrust interfaces."
  type        = string
}

variable "trust_subnet_name" {
  description = "Name of the existing ALZ Hub trust subnet for PAN-OS trust interfaces and Internal LB."
  type        = string
}

variable "internal_lb_private_ip_address" {
  description = "Static private IP for the Internal Standard LB frontend in the trust subnet. Must match ALZ hub_router_ip_address."
  type        = string
  validation {
    condition     = can(regex("^(\\d{1,3}\\.){3}\\d{1,3}$", var.internal_lb_private_ip_address))
    error_message = "internal_lb_private_ip_address must be a valid IPv4 address."
  }
}

variable "enable_external_load_balancer" {
  description = "Deploy an External Standard Load Balancer in front of the untrust subnet. Set false for Internal-LB-only Day-1 deployments."
  type        = bool
  default     = true
}

variable "zones" {
  description = "Availability Zones for the zone-redundant Standard Load Balancers and External LB Public IP."
  type        = list(string)
  default     = ["1", "2", "3"]
}

variable "vmss_zones" {
  description = "Availability Zones for the Flexible VMSS instances (at least 2 zones for zone-balanced HA)."
  type        = list(string)
  default     = ["1", "2"]
  validation {
    condition     = length(var.vmss_zones) >= 2
    error_message = "Specify at least 2 Availability Zones for zone-redundant VMSS high availability."
  }
}

variable "platform_fault_domain_count" {
  description = "Fault domain count for Flexible VMSS. Must be 1 when spanning Availability Zones in Azure."
  type        = number
  default     = 1
}

variable "vm_size" {
  description = "Gen1-capable Azure VM size with Accelerated Networking (Standard_D16s_v5 for 16 vCPU prod; Standard_D8s_v5/D8s_v3 for smaller sandboxes)."
  type        = string
  default     = "Standard_D16s_v5"
}

variable "os_disk_type" {
  description = "Managed disk SKU for PAN-OS OS disks (Standard_LRS, StandardSSD_LRS, or Premium_LRS)."
  type        = string
  default     = "Premium_LRS"
}

variable "panos_image" {
  description = "Azure Marketplace image settings for Palo Alto VM-Series."
  type = object({
    publisher               = optional(string, "paloaltonetworks")
    offer                   = optional(string, "vmseries-flex")
    sku                     = optional(string, "byol")
    version                 = optional(string, "11.1.1305")
    enable_marketplace_plan = optional(bool, true)
  })
  default = {}
}

variable "accept_marketplace_terms" {
  description = "Accept the Azure Marketplace legal terms on the Connectivity subscription via azurerm_marketplace_agreement (protected with prevent_destroy)."
  type        = bool
  default     = true
}

variable "enable_legacy_vm_nva_tag" {
  description = "Apply the Microsoft LegacyVMNVA='' opt-out tag to prevent placement on Azure MANA hardware while running PAN-OS < 12.1.5 (valid through May 31, 2027)."
  type        = bool
  default     = true
}

variable "dataplane_interface_order" {
  description = "Order of PAN-OS dataplane NICs after eth0 (mgmt): 'untrust_first' (eth1/1=untrust, eth1/2=trust) or 'trust_first' (eth1/1=trust, eth1/2=untrust). Must match Panorama template."
  type        = string
  default     = "untrust_first"
  validation {
    condition     = contains(["untrust_first", "trust_first"], var.dataplane_interface_order)
    error_message = "dataplane_interface_order must be either 'untrust_first' or 'trust_first'."
  }
}

variable "panos_admin_username" {
  description = "Initial PAN-OS administrator username."
  type        = string
  default     = "panadmin"
}

variable "panos_admin_password" {
  description = "Initial PAN-OS administrator password. Supply via TF_VAR_panos_admin_password (Key Vault or GitHub Secret) or leave null to auto-generate in sandbox."
  type        = string
  default     = null
  sensitive   = true
}

variable "disable_password_authentication" {
  description = "Disable SSH password authentication on PAN-OS instances (requires panos_ssh_public_keys when true)."
  type        = bool
  default     = false
}

variable "panos_ssh_public_keys" {
  description = "Optional list of SSH public key contents for the PAN-OS admin account."
  type        = list(string)
  default     = []
}

variable "panorama" {
  description = "Optional on-premises Panorama Day-0 bootstrap registration inputs provided by Palo Alto / Cyber Engineering. Leave unset for standalone sandbox testing."
  type = object({
    server_ip      = optional(string)
    device_group   = optional(string)
    template_stack = optional(string)
  })
  default = {}
}

variable "panos_vm_auth_key" {
  description = "Optional Panorama VM registration auth key. Supply via TF_VAR_panos_vm_auth_key from Key Vault or GitHub Secrets; never commit to git."
  type        = string
  default     = null
  sensitive   = true
}

variable "bootstrap_options" {
  description = "Additional PAN-OS init-cfg key/value options merged with Panorama settings and passed via Azure custom_data."
  type        = map(string)
  default = {
    type = "dhcp-client"
  }
}

variable "encryption_at_host_enabled" {
  description = "Enable Azure Encryption at Host on VMSS instances (requires Microsoft.Compute/EncryptionAtHost registered on Connectivity)."
  type        = bool
  default     = true
}

variable "accelerated_networking" {
  description = "Enable Azure Accelerated Networking (SR-IOV) on PAN-OS dataplane NICs (always disabled on mgmt eth0)."
  type        = bool
  default     = true
}

variable "enable_boot_diagnostics" {
  description = "Enable Azure managed boot diagnostics on VMSS instances for serial console troubleshooting."
  type        = bool
  default     = true
}

variable "autoscaling_configuration" {
  description = "Common autoscaling settings for the Palo Alto VMSS."
  type = object({
    application_insights_id = optional(string)
    default_count           = optional(number, 2)
    scale_in_policy         = optional(string, "Default")
    scale_in_force_deletion = optional(bool, false)
    notification_emails     = optional(list(string), [])
    webhooks_uris           = optional(map(string), {})
  })
  default = {}
}

variable "autoscaling_profiles" {
  description = "Autoscaling profiles passed to swfw-modules//modules/vmss. Defaults to a baseline Azure CPU autoscale profile (min 2, default 2, max 4); pass [] for fixed instance count."
  type = list(object({
    name          = string
    minimum_count = optional(number)
    default_count = number
    maximum_count = optional(number)
    recurrence = optional(object({
      timezone   = optional(string)
      days       = list(string)
      start_time = string
      end_time   = string
    }))
    scale_rules = optional(list(object({
      name = string
      scale_out_config = object({
        threshold                  = number
        operator                   = optional(string, ">=")
        grain_window_minutes       = number
        grain_aggregation_type     = optional(string, "Average")
        aggregation_window_minutes = number
        aggregation_window_type    = optional(string, "Average")
        cooldown_window_minutes    = number
        change_count_by            = optional(number, 1)
      })
      scale_in_config = object({
        threshold                  = number
        operator                   = optional(string, "<=")
        grain_window_minutes       = optional(number)
        grain_aggregation_type     = optional(string, "Average")
        aggregation_window_minutes = optional(number)
        aggregation_window_type    = optional(string, "Average")
        cooldown_window_minutes    = number
        change_count_by            = optional(number, 1)
      })
    })), [])
  }))
  default = [
    {
      name          = "default_profile"
      default_count = 2
      minimum_count = 2
      maximum_count = 4
      scale_rules = [
        {
          name = "Percentage CPU"
          scale_out_config = {
            threshold                  = 75
            grain_window_minutes       = 5
            aggregation_window_minutes = 15
            cooldown_window_minutes    = 30
          }
          scale_in_config = {
            threshold               = 35
            cooldown_window_minutes = 60
          }
        }
      ]
    }
  ]
}

variable "logging_disks" {
  description = "Optional additional data disks for local PAN-OS logging (leave empty when forwarding logs to Panorama log collectors)."
  type = map(object({
    size      = optional(string, "2048")
    lun       = string
    disk_type = optional(string, "StandardSSD_LRS")
  }))
  default = {}
}

variable "health_probe" {
  description = "Health probe settings shared by the Internal and External Standard Load Balancers."
  type = object({
    name                = optional(string, "probe-panos-http")
    protocol            = optional(string, "Http")
    port                = optional(number, 80)
    interval_in_seconds = optional(number, 5)
    probe_threshold     = optional(number, 2)
    request_path        = optional(string, "/unauth/php/health.php")
  })
  default = {}
}

variable "external_lb_inbound_rules" {
  description = "Map of inbound load-balancing rules for the External Standard Load Balancer (used when enable_external_load_balancer is true)."
  type = map(object({
    name                    = string
    protocol                = string
    port                    = number
    backend_port            = optional(number)
    floating_ip             = optional(bool, true)
    session_persistence     = optional(string, "Default")
    idle_timeout_in_minutes = optional(number, 4)
  }))
  default = {
    https = {
      name     = "rule-https-443"
      protocol = "Tcp"
      port     = 443
    }
    http = {
      name     = "rule-http-80"
      protocol = "Tcp"
      port     = 80
    }
  }
}

variable "key_vault_id" {
  description = "Optional Azure Key Vault resource ID to store an auto-generated PAN-OS admin password when store_password_in_key_vault is true."
  type        = string
  default     = null
}

variable "store_password_in_key_vault" {
  description = "When true and key_vault_id is set, saves the PAN-OS admin password as a secret in Key Vault."
  type        = bool
  default     = false
}

variable "log_analytics_workspace_id" {
  description = "Optional ALZ Management Log Analytics Workspace resource ID for Standard Load Balancer diagnostic logs and metrics."
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags applied to all resources created by this repository."
  type        = map(string)
  default = {
    deployed_by = "terraform"
    workload    = "palo-alto-nva-vmss"
  }
}
