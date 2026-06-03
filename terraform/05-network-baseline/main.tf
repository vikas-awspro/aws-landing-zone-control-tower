################################################################################
# 05-network-baseline (Network account)
#
# Runs in the Network account context (provider.assume_role hops there). Builds:
#   - VPC IPAM with four pools (prod, nonprod, infra, sandbox)
#   - Transit Gateway with three route tables (Prod / NonProd / Infrastructure)
#   - TGW share to entire org via RAM (auto-shares with new accounts)
#   - Centralised egress VPC with NAT Gateways across 3 AZs
#   - AWS Network Firewall for north-south inspection
#
# Workload accounts attach their VPCs to this TGW. Per-account VPC creation
# happens in the workload account's AFT customisations using IPAM allocations.
################################################################################

# ── VPC IPAM ─────────────────────────────────────────────────────────────────
resource "aws_vpc_ipam" "main" {
  description = "Landing zone IPAM — central CIDR allocation"
  operating_regions {
    region_name = "ap-south-1"
  }
  operating_regions {
    region_name = "ap-southeast-1"
  }
  tags = local.tags
}

resource "aws_vpc_ipam_pool" "top" {
  description    = "Top-level pool 10/8 — splits into env-specific child pools"
  address_family = "ipv4"
  ipam_scope_id  = aws_vpc_ipam.main.private_default_scope_id
  locale         = "ap-south-1"
  tags           = local.tags
}

resource "aws_vpc_ipam_pool_cidr" "top" {
  ipam_pool_id = aws_vpc_ipam_pool.top.id
  cidr         = "10.0.0.0/8"
}

resource "aws_vpc_ipam_pool" "prod" {
  description                       = "Prod workload VPC CIDR pool"
  address_family                    = "ipv4"
  ipam_scope_id                     = aws_vpc_ipam.main.private_default_scope_id
  source_ipam_pool_id               = aws_vpc_ipam_pool.top.id
  locale                            = "ap-south-1"
  allocation_default_netmask_length = 22
  tags                              = local.tags
}

resource "aws_vpc_ipam_pool_cidr" "prod" {
  ipam_pool_id = aws_vpc_ipam_pool.prod.id
  cidr         = "10.0.0.0/10"
}

resource "aws_vpc_ipam_pool" "nonprod" {
  description                       = "NonProd workload VPC CIDR pool"
  address_family                    = "ipv4"
  ipam_scope_id                     = aws_vpc_ipam.main.private_default_scope_id
  source_ipam_pool_id               = aws_vpc_ipam_pool.top.id
  locale                            = "ap-south-1"
  allocation_default_netmask_length = 22
  tags                              = local.tags
}

resource "aws_vpc_ipam_pool_cidr" "nonprod" {
  ipam_pool_id = aws_vpc_ipam_pool.nonprod.id
  cidr         = "10.64.0.0/10"
}

resource "aws_vpc_ipam_pool" "infrastructure" {
  description                       = "Infrastructure accounts (Network, Shared Services, DevOps Tooling)"
  address_family                    = "ipv4"
  ipam_scope_id                     = aws_vpc_ipam.main.private_default_scope_id
  source_ipam_pool_id               = aws_vpc_ipam_pool.top.id
  locale                            = "ap-south-1"
  allocation_default_netmask_length = 22
  tags                              = local.tags
}

resource "aws_vpc_ipam_pool_cidr" "infrastructure" {
  ipam_pool_id = aws_vpc_ipam_pool.infrastructure.id
  cidr         = "10.128.0.0/12"
}

# Sandbox accounts get a separate non-overlapping range.
resource "aws_vpc_ipam_pool" "sandbox" {
  description                       = "Sandbox developer accounts — separate range, no on-prem routing"
  address_family                    = "ipv4"
  ipam_scope_id                     = aws_vpc_ipam.main.private_default_scope_id
  locale                            = "ap-south-1"
  allocation_default_netmask_length = 24
  tags                              = local.tags
}

resource "aws_vpc_ipam_pool_cidr" "sandbox" {
  ipam_pool_id = aws_vpc_ipam_pool.sandbox.id
  cidr         = "172.16.0.0/12"
}

# ── Share IPAM pools to all org accounts ────────────────────────────────────
resource "aws_ram_resource_share" "ipam_pools" {
  name                      = "lz-ipam-pools"
  allow_external_principals = false
  tags                      = local.tags
}

resource "aws_ram_principal_association" "ipam_pools_org" {
  principal          = data.aws_organizations_organization.current.arn
  resource_share_arn = aws_ram_resource_share.ipam_pools.arn
}

resource "aws_ram_resource_association" "ipam_prod" {
  resource_arn       = aws_vpc_ipam_pool.prod.arn
  resource_share_arn = aws_ram_resource_share.ipam_pools.arn
}

resource "aws_ram_resource_association" "ipam_nonprod" {
  resource_arn       = aws_vpc_ipam_pool.nonprod.arn
  resource_share_arn = aws_ram_resource_share.ipam_pools.arn
}

# ── Transit Gateway ──────────────────────────────────────────────────────────
resource "aws_ec2_transit_gateway" "main" {
  description                     = "Landing zone TGW — hub for all workload VPCs"
  amazon_side_asn                 = 64512
  default_route_table_association = "disable" # we manage associations explicitly
  default_route_table_propagation = "disable"
  dns_support                     = "enable"
  vpn_ecmp_support                = "enable"
  multicast_support               = "disable"

  tags = local.tags
}

resource "aws_ec2_transit_gateway_route_table" "production" {
  transit_gateway_id = aws_ec2_transit_gateway.main.id
  tags               = merge(local.tags, { Name = "tgw-rt-production" })
}

resource "aws_ec2_transit_gateway_route_table" "nonproduction" {
  transit_gateway_id = aws_ec2_transit_gateway.main.id
  tags               = merge(local.tags, { Name = "tgw-rt-nonproduction" })
}

resource "aws_ec2_transit_gateway_route_table" "infrastructure" {
  transit_gateway_id = aws_ec2_transit_gateway.main.id
  tags               = merge(local.tags, { Name = "tgw-rt-infrastructure" })
}

# ── TGW shared to entire org via RAM ────────────────────────────────────────
resource "aws_ram_resource_share" "tgw" {
  name                      = "lz-transit-gateway"
  allow_external_principals = false
  tags                      = local.tags
}

resource "aws_ram_principal_association" "tgw_org" {
  principal          = data.aws_organizations_organization.current.arn
  resource_share_arn = aws_ram_resource_share.tgw.arn
}

resource "aws_ram_resource_association" "tgw" {
  resource_arn       = aws_ec2_transit_gateway.main.arn
  resource_share_arn = aws_ram_resource_share.tgw.arn
}

data "aws_organizations_organization" "current" {}

locals {
  tags = {
    ManagedBy  = "terraform"
    Repository = "aws-landing-zone-control-tower"
    Stage      = "05-network-baseline"
  }
}
