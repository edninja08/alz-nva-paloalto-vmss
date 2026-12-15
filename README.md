# ALZ Palo Alto VM-Series Flexible VMSS NVA

Deploys a zone-redundant **Palo Alto Networks VM-Series Virtual Machine Scale Set (Flexible orchestration)** behind **Azure Standard Load Balancers** (Internal HA-Ports LB + optional External Inbound LB) into an existing Azure Landing Zones (ALZ) Hub Virtual Network.

Built on the official Palo Alto Networks Terraform modules ([`PaloAltoNetworks/swfw-modules/azurerm`](https://registry.terraform.io/modules/PaloAltoNetworks/swfw-modules/azurerm/3.6.1) `v3.6.1`):
- `//modules/vmss` — Flexible orchestration (`orchestration_type = "Flexible"`), `Standard_D16s_v5` (Gen1-capable, 16 vCPU, Accelerated Networking), PAN-OS `11.1.1305` BYOL, `platform_fault_domain_count = 1`, zone-balanced across Availability Zones
- `//modules/loadbalancer` — Internal Standard HA-Ports LB (`10.0.0.4` in lab; `172.24.1.4` in prod) + optional External Standard LB (`enable_external_load_balancer`)
- `azurerm_marketplace_agreement` — Subscription-level Marketplace terms acceptance protected with `lifecycle { prevent_destroy = true }`
- **Azure MANA Opt-Out:** Applies Microsoft's exact `LegacyVMNVA = ""` tag on the VMSS so PAN-OS `11.1.x` avoids placement on MANA-enabled hardware (valid through **May 31, 2027**; plan upgrade to Panorama + PAN-OS `12.1.5+` beforehand)
- **Private-only management (`eth0`):** No public IP on management NICs; Panorama Day-0 registration (`panorama-server`, `vm-auth-key`, `dgname`, `tplname`) injected via `bootstrap_options` (`custom_data`) with secrets pulled from Key Vault or GitHub Secrets

---

## Repository Ownership Boundary

| ALZ Platform Repository (Apply First) | This Firewall Repository | On-Premises Panorama (PANW / Cyber Eng) |
|---|---|---|
| Hub VNet and NVA subnets (`mgmt`, `untrust`, `trust`) | Firewall Resource Group | Panorama server (`11.1.13-h19`) |
| Subnet-level NSGs *(swfw-modules `vmss` does not expose NIC NSGs)* | `azurerm_marketplace_agreement` (`prevent_destroy = true`) | Device Group & Template Stack |
| `hub_router_ip_address` / UDRs | Internal HA-Ports Standard LB (+ optional External LB) | Software Firewall Licensing plugin / Flex credits |
| Built-in `LegacyVMNVA` Azure Policy (`e87a87f5-e6dd-4919-be21-abb0a4ea4630`) | Flexible VMSS + `LegacyVMNVA = ""` tag + Autoscale + LB Diagnostics | PAN-OS interfaces, VR routes, NAT, security rules |

---

## Lab Defaults vs. Production Reference Overrides

`terraform.tfvars` is tailored to the local `alz-lab` deployment (`centralus`, `10.0.0.0/22`). Update these values when targeting another environment (for example, CUNY East US production):

| Variable | Local `alz-lab` Default | Production Example (East US) |
|---|---|---|
| `subscription_id` | `6f05eb73-cfa6-4227-8b75-9f317e8048dd` | Connectivity subscription ID |
| `location` | `centralus` | `eastus` |
| `environment` | `lab` | `prod` |
| `hub_virtual_network_name` | `vnet-hub-centralus` (`10.0.0.0/22`) | East US Hub VNet (`172.24.0.0/22`) |
| `mgmt_subnet_name` | `subnet-nva-mgmt-centralus` (`10.0.1.0/26`) | Mgmt subnet (`172.24.0.128/26`) |
| `untrust_subnet_name` | `subnet-nva-untrust-centralus` (`10.0.0.192/26`) | Untrust subnet (`172.24.0.192/26`) |
| `trust_subnet_name` | `subnet-nva-trust-centralus` (`10.0.0.0/26`) | `subnet-nva-eastus` (`172.24.1.0/25`) |
| `internal_lb_private_ip_address` | `10.0.0.4` | `172.24.1.4` |
| `vm_size` | `Standard_D16s_v5` *(or `Standard_D8s_v5`/`D8s_v3` in quota-limited sandbox)* | `Standard_D16s_v5` |
| `panos_image.version` | `11.1.1305` | `11.1.1305` |
| `panorama` | Unset (standalone lab) | `server_ip`, `device_group`, `template_stack` + `TF_VAR_panos_vm_auth_key` |

---

## Prerequisites

### 1. ALZ Platform Repository (Apply First)
1. Provision the three firewall subnets (`mgmt`, `untrust`, `trust`) in the Hub VNet (`assign_generated_route_table = false` on `mgmt`/`untrust`, `default_outbound_access_enabled = false` on `mgmt`, and `hub_router_ip_address` matching `internal_lb_private_ip_address`).
2. Attach subnet-level NSGs in the ALZ Platform repo (lock down `mgmt` to Bastion + Panorama ports `3978`/`28443`/`443`/`22` and deny `Internet` outbound).
3. Assign Microsoft's built-in **`LegacyVMNVA` Azure Policy** (`/providers/Microsoft.Authorization/policyDefinitions/e87a87f5-e6dd-4919-be21-abb0a4ea4630`, version `1.*.*`, `Modify` effect) to the `connectivity` Management Group in ALZ `lib/`.

### 2. Connectivity Subscription Checks
```bash
# Check Dsv5 vCPU quota (need >= 32 vCPUs for 2x D16s_v5; recommend 64-96 for autoscale)
az vm list-usage --subscription <CONNECTIVITY_SUB_ID> --location <LOCATION> \
  --query "[?contains(name.value, 'standardDSv5Family')]" -o table

# Register Encryption at Host (or set encryption_at_host_enabled = false in sandbox)
az feature register --subscription <CONNECTIVITY_SUB_ID> --namespace Microsoft.Compute --name EncryptionAtHost
az feature show --subscription <CONNECTIVITY_SUB_ID> --namespace Microsoft.Compute --name EncryptionAtHost --query properties.state -o tsv
# Once "Registered":
az provider register --subscription <CONNECTIVITY_SUB_ID> --namespace Microsoft.Compute
```

### 3. One-Time Dedicated State Container & OIDC Identities
Reuse the existing ALZ state Storage Account (preserving its Private Endpoint and Private DNS), but isolate state in its own blob container with dedicated least-privilege Managed Identities:

```bash
# 1) Create dedicated state container via ARM control plane (works even with public_network_access_enabled = false)
az rest --method put \
  --uri "https://management.azure.com/subscriptions/<MGMT_SUB_ID>/resourceGroups/<STATE_RG>/providers/Microsoft.Storage/storageAccounts/<STATE_SA>/blobServices/default/containers/tfstate-nva-paloalto?api-version=2023-01-01" \
  --body '{"properties":{"publicAccess":"None"}}'

# 2) Create dedicated firewall OIDC identities
az identity create --subscription <MGMT_SUB_ID> -g <IDENTITY_RG> -n id-panfw-plan -l <LOCATION>
az identity create --subscription <MGMT_SUB_ID> -g <IDENTITY_RG> -n id-panfw-apply -l <LOCATION>

PLAN_PRINCIPAL_ID=$(az identity show --subscription <MGMT_SUB_ID> -g <IDENTITY_RG> -n id-panfw-plan --query principalId -o tsv)
APPLY_PRINCIPAL_ID=$(az identity show --subscription <MGMT_SUB_ID> -g <IDENTITY_RG> -n id-panfw-apply --query principalId -o tsv)

CONTAINER_SCOPE="/subscriptions/<MGMT_SUB_ID>/resourceGroups/<STATE_RG>/providers/Microsoft.Storage/storageAccounts/<STATE_SA>/blobServices/default/containers/tfstate-nva-paloalto"
CONN_SCOPE="/subscriptions/<CONNECTIVITY_SUB_ID>"

# 3) Least-privilege RBAC (no Management Group root access)
az role assignment create --assignee-object-id "$PLAN_PRINCIPAL_ID" --assignee-principal-type ServicePrincipal --role "Reader" --scope "$CONN_SCOPE"
az role assignment create --assignee-object-id "$PLAN_PRINCIPAL_ID" --assignee-principal-type ServicePrincipal --role "Storage Blob Data Contributor" --scope "$CONTAINER_SCOPE"

az role assignment create --assignee-object-id "$APPLY_PRINCIPAL_ID" --assignee-principal-type ServicePrincipal --role "Contributor" --scope "$CONN_SCOPE"
az role assignment create --assignee-object-id "$APPLY_PRINCIPAL_ID" --assignee-principal-type ServicePrincipal --role "Storage Blob Data Contributor" --scope "$CONTAINER_SCOPE"

# 4) OIDC Federated Credentials (replace <ORG>/<REPO>)
az identity federated-credential create --subscription <MGMT_SUB_ID> -g <IDENTITY_RG> \
  --identity-name id-panfw-plan --name fc-panfw-plan \
  --issuer "https://token.actions.githubusercontent.com" --audience "api://AzureADTokenExchange" \
  --subject "repo:<ORG>/<REPO>:environment:panfw-plan"

az identity federated-credential create --subscription <MGMT_SUB_ID> -g <IDENTITY_RG> \
  --identity-name id-panfw-apply --name fc-panfw-apply \
  --issuer "https://token.actions.githubusercontent.com" --audience "api://AzureADTokenExchange" \
  --subject "repo:<ORG>/<REPO>:environment:panfw-apply"
```

*(If reading secrets from an existing Key Vault, grant `Key Vault Secrets User` to both `$PLAN_PRINCIPAL_ID` and `$APPLY_PRINCIPAL_ID`, and verify the bootstrap ACI runner VNet can reach that Key Vault. If attaching LB diagnostics to the Management Log Analytics Workspace, also grant `Reader` to plan and `Log Analytics Contributor` to apply on the workspace.)*

---

## GitHub Actions Setup (Free Org vs. GitHub Enterprise)

### Free GitHub / Free Organization (Lab Setup)
- **Repository visibility:** On GitHub Free, **Environment protection rules (Required Reviewers) and branch protection require a Public repository** (matching how the ALZ bootstrap module handles Free orgs). Never commit passwords, auth keys, or secrets to the repo.
- **Self-hosted runners (`runs-on: self-hosted`):** GitHub Free does not support custom Org Runner Groups. Register 1–2 lightweight ACI runner containers to this repository inside your **existing ALZ bootstrap ACI subnet + ACR + ACI Managed Identity**, or switch `runs-on` to `ubuntu-latest` if your sandbox state storage allows public access.

### GitHub Enterprise (Production Setup — e.g., `CUNY-CIS`)
- **Repository visibility:** **Private**.
- **Reuse existing ALZ ACI runners directly:** Add this repository to the existing Organization Runner Group (**Org Settings → Actions → Runner groups → Selected repositories**), then change `runs-on: self-hosted` in `.github/workflows/ci.yaml` and `.github/workflows/cd.yaml` to:
  ```yaml
  runs-on:
    group: <existing-alz-runner-group-name>
  ```

### Environments & Variables (Both Plans)
1. **Environments:**
   - `panfw-plan` — no branch restriction; Environment Variable `AZURE_CLIENT_ID = <id-panfw-plan clientId>`.
   - `panfw-apply` — **Required reviewers** enabled + **Protected branches only (`main`)**; Environment Variable `AZURE_CLIENT_ID = <id-panfw-apply clientId>`.
2. **Repository Variables** (`Settings → Secrets and variables → Actions → Variables`):
   - `AZURE_TENANT_ID`
   - `AZURE_SUBSCRIPTION_ID` *(Management/Bootstrap subscription ID hosting the Terraform state storage account)*
   - `BACKEND_AZURE_RESOURCE_GROUP_NAME`
   - `BACKEND_AZURE_STORAGE_ACCOUNT_NAME`
   - `BACKEND_AZURE_STORAGE_ACCOUNT_CONTAINER_NAME` *(e.g., `tfstate-nva-paloalto`)*
   - *(Optional Key Vault)* `PANOS_KEY_VAULT_NAME`, `PANOS_ADMIN_PASSWORD_SECRET_NAME`, `PANOS_VM_AUTH_KEY_SECRET_NAME`
3. **Optional GitHub Secrets** *(fallback when not using Key Vault)*:
   - `PANOS_ADMIN_PASSWORD`
   - `PANOS_VM_AUTH_KEY`

---

## Local Validation

```bash
terraform fmt -check -recursive
terraform init -backend=false
terraform validate
terraform test
```
