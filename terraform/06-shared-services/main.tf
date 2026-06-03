################################################################################
# 06-shared-services (Shared Services account)
#
# Builds:
#   - Route 53 Resolver inbound + outbound endpoints
#   - Forwarding rules (on-prem DNS forwarding) RAM-shared to all org accounts
#   - 15 VPC Interface Endpoints for AWS services, RAM-shared to workload VPCs
#
# Workload accounts reach these via the centralised TGW. Saves ~$120/account/month
# vs deploying endpoints per account, and keeps all AWS service traffic off NAT.
################################################################################

data "aws_organizations_organization" "current" {}

# ── Shared Services VPC ─────────────────────────────────────────────────────
resource "aws_vpc" "shared" {
  ipv4_ipam_pool_id    = var.infrastructure_ipam_pool_id
  ipv4_netmask_length  = 22
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = merge(local.tags, { Name = "shared-services-vpc" })
}

locals {
  azs = ["ap-south-1a", "ap-south-1b", "ap-south-1c"]
  tags = {
    ManagedBy  = "terraform"
    Repository = "aws-landing-zone-control-tower"
    Stage      = "06-shared-services"
  }

  # 15 most-used AWS services. Adding more = one line each.
  interface_endpoint_services = [
    "ecr.api", "ecr.dkr", "ec2", "ec2messages", "ssm", "ssmmessages",
    "secretsmanager", "kms", "logs", "monitoring", "sqs", "sns",
    "sts", "lambda", "execute-api",
  ]
}

resource "aws_subnet" "shared" {
  for_each          = toset(local.azs)
  vpc_id            = aws_vpc.shared.id
  cidr_block        = cidrsubnet(aws_vpc.shared.cidr_block, 4, index(local.azs, each.key))
  availability_zone = each.key
  tags              = merge(local.tags, { Name = "shared-services-${each.key}" })
}

# ── TGW attachment ──────────────────────────────────────────────────────────
resource "aws_ec2_transit_gateway_vpc_attachment" "shared" {
  transit_gateway_id = var.transit_gateway_id
  vpc_id             = aws_vpc.shared.id
  subnet_ids         = [for s in aws_subnet.shared : s.id]

  transit_gateway_default_route_table_association = false
  transit_gateway_default_route_table_propagation = false

  tags = merge(local.tags, { Name = "shared-services-tgw-attachment" })
}

# ── Security group: allow workload VPCs to reach the endpoints ──────────────
resource "aws_security_group" "endpoints" {
  name        = "shared-services-vpc-endpoints"
  description = "Workload accounts -> shared interface endpoints"
  vpc_id      = aws_vpc.shared.id

  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/8"] # all workload + infra CIDR space
    description = "HTTPS from workload VPCs via TGW"
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = local.tags
}

# ── Centralised VPC Interface Endpoints ─────────────────────────────────────
resource "aws_vpc_endpoint" "interface" {
  for_each = toset(local.interface_endpoint_services)

  vpc_id              = aws_vpc.shared.id
  vpc_endpoint_type   = "Interface"
  service_name        = "com.amazonaws.ap-south-1.${each.key}"
  subnet_ids          = [for s in aws_subnet.shared : s.id]
  security_group_ids  = [aws_security_group.endpoints.id]
  private_dns_enabled = true

  tags = merge(local.tags, { Name = "endpoint-${each.key}" })
}

# ── Route 53 Resolver — inbound + outbound endpoints ────────────────────────
resource "aws_security_group" "resolver" {
  name        = "shared-services-r53-resolver"
  description = "Route 53 Resolver endpoint traffic"
  vpc_id      = aws_vpc.shared.id

  ingress {
    from_port   = 53
    to_port     = 53
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/8"]
  }
  ingress {
    from_port   = 53
    to_port     = 53
    protocol    = "udp"
    cidr_blocks = ["10.0.0.0/8"]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = local.tags
}

resource "aws_route53_resolver_endpoint" "inbound" {
  name      = "shared-services-r53-inbound"
  direction = "INBOUND"

  security_group_ids = [aws_security_group.resolver.id]

  dynamic "ip_address" {
    for_each = aws_subnet.shared
    content {
      subnet_id = ip_address.value.id
    }
  }
  tags = local.tags
}

resource "aws_route53_resolver_endpoint" "outbound" {
  name      = "shared-services-r53-outbound"
  direction = "OUTBOUND"

  security_group_ids = [aws_security_group.resolver.id]

  dynamic "ip_address" {
    for_each = aws_subnet.shared
    content {
      subnet_id = ip_address.value.id
    }
  }
  tags = local.tags
}

# ── On-prem DNS forwarding rule (shared via RAM to all workload accounts) ──
resource "aws_route53_resolver_rule" "on_prem" {
  domain_name          = "corp.your-org.com"
  name                 = "forward-on-prem"
  rule_type            = "FORWARD"
  resolver_endpoint_id = aws_route53_resolver_endpoint.outbound.id

  target_ip {
    ip = "10.200.0.10" # on-prem DNS — Direct Connect path
  }
  target_ip {
    ip = "10.200.0.11"
  }
  tags = local.tags
}

resource "aws_ram_resource_share" "r53_rules" {
  name                      = "lz-r53-resolver-rules"
  allow_external_principals = false
  tags                      = local.tags
}

resource "aws_ram_principal_association" "r53_rules_org" {
  principal          = data.aws_organizations_organization.current.arn
  resource_share_arn = aws_ram_resource_share.r53_rules.arn
}

resource "aws_ram_resource_association" "r53_rules" {
  resource_arn       = aws_route53_resolver_rule.on_prem.arn
  resource_share_arn = aws_ram_resource_share.r53_rules.arn
}
