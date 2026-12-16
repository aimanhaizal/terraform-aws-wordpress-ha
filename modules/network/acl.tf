resource "aws_network_acl" "tier" {
  for_each   = toset(local.tiers)
  vpc_id     = aws_vpc.site.id
  subnet_ids = [for key, subnet in local.subnets : aws_subnet.tier[key].id if subnet.tier == each.key]
  tags       = { Name = "school-${each.key}" }
}

locals {
  # Each row expands to one rule per peer CIDR. Unmatched traffic is denied.
  internet = ["0.0.0.0/0"]
  app      = var.subnet_cidrs.application
  flows = {
    public = {
      inbound = {
        https   = [443, 443, local.internet]
        returns = [1024, 65535, local.internet]
      }
      outbound = {
        http    = [80, 80, local.app]
        https   = [443, 443, local.internet]
        returns = [1024, 65535, local.internet]
      }
    }
    application = {
      inbound = {
        http    = [80, 80, var.subnet_cidrs.public]
        nfs     = [2049, 2049, local.app]
        returns = [1024, 65535, local.internet]
      }
      outbound = {
        https   = [443, 443, local.internet]
        mysql   = [3306, 3306, var.subnet_cidrs.database]
        nfs     = [2049, 2049, local.app]
        returns = [1024, 65535, concat(var.subnet_cidrs.public, local.app)]
      }
    }
    database = {
      inbound  = { mysql = [3306, 3306, local.app] }
      outbound = { returns = [1024, 65535, local.app] }
    }
  }
  acl_rules = flatten([for tier, directions in local.flows : [
    for direction, flows in directions : [
      for name, ports in flows : [
        for i, cidr in ports[2] : {
          key    = "${tier}-${direction}-${name}-${i}"
          tier   = tier
          egress = direction == "outbound"
          number = 100 + index(keys(flows), name) * 10 + i
          from   = ports[0]
          to     = ports[1]
          cidr   = cidr
        }
      ]
    ]
  ]])
}
resource "aws_network_acl_rule" "tcp" {
  for_each       = { for rule in local.acl_rules : rule.key => rule }
  network_acl_id = aws_network_acl.tier[each.value.tier].id
  rule_number    = each.value.number
  egress         = each.value.egress
  protocol       = "tcp"
  rule_action    = "allow"
  cidr_block     = each.value.cidr
  from_port      = each.value.from
  to_port        = each.value.to
}
