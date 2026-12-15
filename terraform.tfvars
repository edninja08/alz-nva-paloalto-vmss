# Tailored to the local ALZ lab deployment (/root/accelerator/alz-lab/platform-landing-zone.auto.tfvars).
# Reference overrides for CUNY production are shown in inline comments below.

subscription_id = "6f05eb73-cfa6-4227-8b75-9f317e8048dd" # CUNY prod: Connectivity subscription ID
location        = "centralus"                            # CUNY prod: "eastus"
environment     = "lab"                                  # CUNY prod: "prod"
app_short_name  = "panfw"

# Existing ALZ Hub networking (owned by the ALZ Platform Landing Zone repository)
hub_resource_group_name  = "rg-hub-centralus"             # CUNY prod: East US Hub RG
hub_virtual_network_name = "vnet-hub-centralus"           # CUNY prod: East US Hub VNet (172.24.0.0/22)
mgmt_subnet_name         = "subnet-nva-mgmt-centralus"    # CUNY prod: mgmt subnet (172.24.0.128/26)
untrust_subnet_name      = "subnet-nva-untrust-centralus" # CUNY prod: untrust subnet (172.24.0.192/26)
trust_subnet_name        = "subnet-nva-trust-centralus"   # CUNY prod: "subnet-nva-eastus" (172.24.1.0/25)

# Must match primary_nva_ip_address / hub_router_ip_address in ALZ platform-landing-zone.auto.tfvars
internal_lb_private_ip_address = "10.0.0.4" # CUNY prod: "172.24.1.4"

# Set to false if deploying Internal LB only on Day 1 while untrust egress / BYOIP is finalized.
enable_external_load_balancer = true

# Flexible VMSS sizing & PAN-OS Marketplace image (aligned with Palo Alto recommendation)
# Note: Use Standard_D8s_v5 or Standard_D8s_v3 in sandbox if vCPU quota is limited.
vm_size                     = "Standard_D16s_v5"
vmss_zones                  = ["1", "2"]
platform_fault_domain_count = 1
os_disk_type                = "Premium_LRS"

panos_image = {
  publisher               = "paloaltonetworks"
  offer                   = "vmseries-flex"
  sku                     = "byol"
  version                 = "11.1.1305"
  enable_marketplace_plan = true
}

# Accepts subscription-level Azure Marketplace terms via Terraform (protected with prevent_destroy = true).
accept_marketplace_terms = true

# Adds LegacyVMNVA = "" tag on the VMSS so PAN-OS 11.1 avoids MANA hardware (valid through May 31, 2027).
enable_legacy_vm_nva_tag = true

# Confirm with Palo Alto / Cyber Engineering whether Panorama template expects untrust on eth1/1 ('untrust_first') or trust on eth1/1 ('trust_first').
dataplane_interface_order = "untrust_first"

# On-premises Panorama Day-0 bootstrap inputs (leave commented for standalone sandbox testing).
# Pass panos_vm_auth_key via TF_VAR_panos_vm_auth_key from Key Vault or GitHub Secrets; never commit it here.
# panorama = {
#   server_ip      = "10.x.x.x"
#   device_group   = "DG-Azure-EastUS"
#   template_stack = "TS-Azure-EastUS"
# }

bootstrap_options = {
  type = "dhcp-client"
}

# Starting autoscaling baseline (2 instances across AZs, scaling up to 4 on CPU).
# Set autoscaling_profiles = [] to run a fixed instance count of autoscaling_configuration.default_count.
autoscaling_configuration = {
  default_count           = 2
  scale_in_policy         = "Default"
  scale_in_force_deletion = false
}

# Central ALZ Log Analytics Workspace for Load Balancer diagnostic logs/metrics (set to null to disable)
log_analytics_workspace_id = "/subscriptions/f3a76c93-da57-43ca-b36d-a0fa3ae3084a/resourceGroups/rg-management-centralus/providers/Microsoft.OperationalInsights/workspaces/law-management-centralus"

tags = {
  deployed_by = "terraform"
  source      = "ALZ Palo Alto VMSS NVA"
  environment = "lab"
}
