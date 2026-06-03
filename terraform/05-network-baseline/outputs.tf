output "transit_gateway_id" {
  value = aws_ec2_transit_gateway.main.id
}

output "transit_gateway_arn" {
  value = aws_ec2_transit_gateway.main.arn
}

output "ipam_pool_ids" {
  value = {
    prod           = aws_vpc_ipam_pool.prod.id
    nonprod        = aws_vpc_ipam_pool.nonprod.id
    infrastructure = aws_vpc_ipam_pool.infrastructure.id
    sandbox        = aws_vpc_ipam_pool.sandbox.id
  }
}

output "tgw_route_table_ids" {
  value = {
    production     = aws_ec2_transit_gateway_route_table.production.id
    nonproduction  = aws_ec2_transit_gateway_route_table.nonproduction.id
    infrastructure = aws_ec2_transit_gateway_route_table.infrastructure.id
  }
}

output "egress_vpc_id" {
  value = aws_vpc.egress.id
}
