################################################################################
# Centralised egress VPC (Network account)
#
# Three subnet tiers in 3 AZs:
#   - public      → NAT Gateways + Elastic IPs (stable IPs for partner allowlist)
#   - firewall    → AWS Network Firewall endpoints
#   - tgw-attach  → Transit Gateway VPC attachment
#
# Traffic flow (egress):
#   workload VPC → TGW → tgw-attach subnet → Network Firewall → NAT GW → Internet
################################################################################

resource "aws_vpc" "egress" {
  ipv4_ipam_pool_id    = aws_vpc_ipam_pool.infrastructure.id
  ipv4_netmask_length  = 22 # 10.128.0.0/22
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = merge(local.tags, { Name = "lz-egress-vpc" })
}

locals {
  azs = ["ap-south-1a", "ap-south-1b", "ap-south-1c"]
}

resource "aws_subnet" "public" {
  for_each          = toset(local.azs)
  vpc_id            = aws_vpc.egress.id
  cidr_block        = cidrsubnet(aws_vpc.egress.cidr_block, 4, index(local.azs, each.key))
  availability_zone = each.key
  tags              = merge(local.tags, { Name = "egress-public-${each.key}", Tier = "public" })
}

resource "aws_subnet" "firewall" {
  for_each          = toset(local.azs)
  vpc_id            = aws_vpc.egress.id
  cidr_block        = cidrsubnet(aws_vpc.egress.cidr_block, 4, index(local.azs, each.key) + 3)
  availability_zone = each.key
  tags              = merge(local.tags, { Name = "egress-fw-${each.key}", Tier = "firewall" })
}

resource "aws_subnet" "tgw_attach" {
  for_each          = toset(local.azs)
  vpc_id            = aws_vpc.egress.id
  cidr_block        = cidrsubnet(aws_vpc.egress.cidr_block, 4, index(local.azs, each.key) + 6)
  availability_zone = each.key
  tags              = merge(local.tags, { Name = "egress-tgw-${each.key}", Tier = "tgw-attach" })
}

resource "aws_internet_gateway" "egress" {
  vpc_id = aws_vpc.egress.id
  tags   = merge(local.tags, { Name = "egress-igw" })
}

resource "aws_eip" "nat" {
  for_each = toset(local.azs)
  domain   = "vpc"
  tags     = merge(local.tags, { Name = "egress-nat-eip-${each.key}" })
}

resource "aws_nat_gateway" "egress" {
  for_each      = toset(local.azs)
  allocation_id = aws_eip.nat[each.key].id
  subnet_id     = aws_subnet.public[each.key].id
  tags          = merge(local.tags, { Name = "egress-nat-${each.key}" })

  depends_on = [aws_internet_gateway.egress]
}

# ── AWS Network Firewall ─────────────────────────────────────────────────────
resource "aws_networkfirewall_firewall_policy" "egress" {
  name = "lz-egress-firewall-policy"

  firewall_policy {
    stateless_default_actions          = ["aws:forward_to_sfe"]
    stateless_fragment_default_actions = ["aws:forward_to_sfe"]

    stateful_rule_group_reference {
      resource_arn = aws_networkfirewall_rule_group.dns_filter.arn
    }
    stateful_rule_group_reference {
      resource_arn = aws_networkfirewall_rule_group.threat_intel.arn
    }
  }

  tags = local.tags
}

resource "aws_networkfirewall_rule_group" "dns_filter" {
  name     = "lz-dns-filter"
  type     = "STATEFUL"
  capacity = 100

  rule_group {
    rules_source {
      rules_string = <<-RULES
        # Block DNS queries for known malicious domains
        drop dns $HOME_NET any -> any any (msg:"Block known-bad domain"; dns_query; content:"malware-c2.example"; sid:1000001; rev:1;)
        # Allow only HTTPS on standard ports
        pass tls $HOME_NET any -> any 443 (msg:"Allow HTTPS"; sid:1000002; rev:1;)
      RULES
    }
  }

  tags = local.tags
}

resource "aws_networkfirewall_rule_group" "threat_intel" {
  name     = "lz-threat-intel"
  type     = "STATEFUL"
  capacity = 100

  rule_group {
    rules_source {
      rules_source_list {
        generated_rules_type = "DENYLIST"
        target_types         = ["HTTP_HOST", "TLS_SNI"]
        targets              = [".malware.example", ".c2.example"] # populate via threat-intel feed pipeline
      }
    }
  }

  tags = local.tags
}

resource "aws_networkfirewall_firewall" "egress" {
  name                = "lz-egress-firewall"
  firewall_policy_arn = aws_networkfirewall_firewall_policy.egress.arn
  vpc_id              = aws_vpc.egress.id

  dynamic "subnet_mapping" {
    for_each = local.azs
    content {
      subnet_id = aws_subnet.firewall[subnet_mapping.value].id
    }
  }

  tags = local.tags
}

# ── TGW attachment to the egress VPC ────────────────────────────────────────
resource "aws_ec2_transit_gateway_vpc_attachment" "egress" {
  transit_gateway_id                              = aws_ec2_transit_gateway.main.id
  vpc_id                                          = aws_vpc.egress.id
  subnet_ids                                      = [for s in aws_subnet.tgw_attach : s.id]
  transit_gateway_default_route_table_association = false
  transit_gateway_default_route_table_propagation = false

  tags = merge(local.tags, { Name = "egress-vpc-attachment" })
}

# Egress VPC is associated with the Infrastructure route table so all
# workload VPCs can reach it.
resource "aws_ec2_transit_gateway_route_table_association" "egress" {
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.egress.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.infrastructure.id
}

# Default route from Production + NonProduction route tables -> egress VPC
resource "aws_ec2_transit_gateway_route" "prod_to_egress" {
  destination_cidr_block         = "0.0.0.0/0"
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.egress.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.production.id
}

resource "aws_ec2_transit_gateway_route" "nonprod_to_egress" {
  destination_cidr_block         = "0.0.0.0/0"
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.egress.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.nonproduction.id
}
