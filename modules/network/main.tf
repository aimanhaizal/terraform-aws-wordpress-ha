locals {
  tiers = ["public", "application", "database"]
  subnets = merge([for tier in local.tiers : {
    for i, cidr in var.subnet_cidrs[tier] : "${tier}-${i}" => {
      tier = tier
      cidr = cidr
      az   = var.availability_zones[i]
    }
  }]...)
}
resource "aws_vpc" "site" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = "school" }
}
resource "aws_subnet" "tier" {
  for_each                = local.subnets
  vpc_id                  = aws_vpc.site.id
  availability_zone       = each.value.az
  cidr_block              = each.value.cidr
  map_public_ip_on_launch = false
  tags                    = { Name = "school-${each.key}" }
}
resource "aws_internet_gateway" "site" {
  vpc_id = aws_vpc.site.id
}
resource "aws_eip" "nat" {
  domain = "vpc"
}
resource "aws_nat_gateway" "application" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.tier["public-0"].id
  depends_on    = [aws_internet_gateway.site]
}
resource "aws_route_table" "tier" {
  for_each = toset(local.tiers)
  vpc_id   = aws_vpc.site.id
  tags     = { Name = "school-${each.key}" }
}
resource "aws_route" "internet" {
  route_table_id         = aws_route_table.tier["public"].id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.site.id
}
resource "aws_route" "application" {
  route_table_id         = aws_route_table.tier["application"].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.application.id
}
resource "aws_route_table_association" "tier" {
  for_each       = local.subnets
  subnet_id      = aws_subnet.tier[each.key].id
  route_table_id = aws_route_table.tier[each.value.tier].id
}
