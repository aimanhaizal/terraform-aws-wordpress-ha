# Architecture and Terraform dependencies

## System architecture

The two instances illustrate the initial desired capacity. The diagram shows the proposed runtime paths in Singapore. [Mermaid source](system-architecture.mmd)

```mermaid
flowchart TB
  Visitors(["Website visitors"])
  Edge["CloudFront · default viewer certificate<br/>Dynamic pass-through and two static paths"]
  Downloads["Package, image and RDS CA sources"]
  Identity["IAM · EC2 role and instance profile<br/>SSM core and two scoped secret reads"]
  subgraph Region["AWS Singapore · ap-southeast-1"]
    SSM["Systems Manager"]
    Secrets["Secrets Manager<br/>Application login and authentication seed"]
    Master["RDS-managed master secret"]
    CW["CloudWatch · ASG average CPU<br/>Six consecutive 300 s periods"]
    Scale["SimpleScaling · 300 s cooldown<br/>Above 80% add one · below 40% remove one"]
    subgraph VPC["VPC · 10.0.0.0/16 · DNS enabled"]
      IGW["Internet gateway"]
      ALB["One internet-facing ALB · SG alb<br/>TLS 443 · origin token or 403"]
      ASG["EC2 Auto Scaling · private subnets<br/>Min 1 · desired 2 · max 4"]
      subgraph AZA["ap-southeast-1a"]
        subgraph PA["Public · 10.0.0.0/24 · public ACL"]
          LA["ALB subnet A"]
          NAT["Single NAT gateway and EIP"]
        end
        subgraph AA["Private app · 10.0.10.0/24 · application ACL"]
          WA["EC2 · WordPress A · SG ec2"]
          MA["EFS mount target A · SG efs"]
        end
        subgraph DA["Isolated DB · 10.0.20.0/24 · database ACL"]
          Primary[("RDS MySQL primary · SG rds")]
        end
      end
      subgraph AZB["ap-southeast-1b"]
        subgraph PB["Public · 10.0.1.0/24 · public ACL"]
          LB["ALB subnet B"]
        end
        subgraph AB["Private app · 10.0.11.0/24 · application ACL"]
          WB["EC2 · WordPress B · SG ec2"]
          MB["EFS mount target B · SG efs"]
        end
        subgraph DB["Isolated DB · 10.0.21.0/24 · database ACL"]
          Standby[("RDS standby · SG rds")]
        end
      end
    end
    EFS[("Encrypted Regional EFS<br/>Access point /wp-content")]
  end
  Visitors -->|HTTPS 443 or HTTP redirect| Edge
  Edge -->|HTTPS 443 via origin DNS| IGW
  IGW -->|CloudFront prefix list| ALB
  ALB --- LA
  ALB --- LB
  ALB -->|HTTP 80 and readiness| WA
  ALB -->|HTTP 80 and readiness| WB
  WA -->|MySQL TLS 3306| Primary
  WB -->|MySQL TLS 3306| Primary
  Primary ==>|Managed replication| Standby
  WA -->|NFS TLS 2049| MA
  WB -->|NFS TLS 2049| MB
  MA --- EFS
  MB --- EFS
  WA -.->|Egress 443| NAT
  WB -.->|Egress 443| NAT
  NAT -.->|Outbound| IGW
  IGW -.->|HTTPS 443| Downloads
  IGW -.->|Agent HTTPS 443| SSM
  IGW -.->|GetSecretValue 443| Secrets
  Primary -.->|RDS manages| Master
  Identity -.->|Profile| WA
  Identity -.->|Profile| WB
  ASG -.->|Membership| WA
  ASG -.->|Membership| WB
  ASG -.->|EC2 CPU metric by group| CW
  CW -.->|Alarms| Scale
  Scale -.->|Adjust capacity| ASG
  classDef ingressStyle fill:#e0f2fe,stroke:#0369a1,color:#082f49
  classDef app fill:#dcfce7,stroke:#15803d,color:#14532d
  classDef data fill:#ede9fe,stroke:#6d28d9,color:#3b0764
  classDef ops fill:#fef3c7,stroke:#b45309,color:#451a03
  class Edge,ALB,LA,LB ingressStyle
  class WA,WB,ASG app
  class EFS,MA,MB,Primary,Standby data
  class Secrets,Master,Identity,SSM,CW,Scale ops
  linkStyle 14,15,16,17 stroke:#0369a1,stroke-width:2px
  linkStyle 18,19,20,21,22 stroke:#7c3aed,stroke-width:2px
  linkStyle 25,26,27 stroke:#b45309,stroke-width:2px
```

## Reading the system diagram

- The two public subnet labels show one ALB spanning two zones. Both application subnets belong to one ASG and one target group. The two EC2 symbols illustrate initial capacity. Placement can change.
- The three ACL names repeat across six subnets. The four security group names identify permitted peers. See the [traffic tables](architecture-and-security.md) for both directions.
- Each application subnet has a mount target for the same Regional EFS filesystem. RDS controls writer placement. After failover the application follows the DB endpoint. The standby receives replication only.

## Connections and legend

| Graphic | Interpretation |
|---|---|
| Solid arrow | Request direction. Visitors use HTTPS 443 after any HTTP 80 redirect. CloudFront connects over TLS 1.2 to the owned origin name through the public ALB path. The IGW routes packets without terminating TLS. Only the ALB listener checks the token. |
| Solid arrow inside VPC | ALB to both EC2 targets on HTTP 80 including /ready.php. EC2 to the current writer on TLS 3306 and to the mount target on NFS over TLS 2049. Responses follow reverse paths. |
| Thin line without arrow | ALB subnet placement or EFS mount target association. |
| Heavy arrow | RDS-managed synchronous standby replication. No application read or write path to the standby. |
| Blue dashed arrow | Application HTTPS egress from either zone through the first-zone NAT and the IGW to package, image and CA sources. |
| Purple dashed arrow | Agent and secret traffic shares that HTTPS egress path. IAM profile attachment and RDS master secret management are logical relationships. There is no EC2 master-secret read, public SSH or private endpoint. |
| Amber dashed arrow | CloudWatch evaluates EC2 CPUUtilization by group name. Two alarms drive two scaling policies, which adjust the ASG. The group does not publish a separate CPU metric. |
| Neutral dotted membership | Logical group membership, independent of the request path. |

The origin DNS record, matching ACM certificate and temporary administrative access are external prerequisites.

## Terraform module structure

[Mermaid source](module-structure.mmd) · [Module interfaces](module-reference.md)

```mermaid
flowchart TB
  subgraph Root["Root module · 4 additions · local state · AWS provider"]
    Inputs["Root variables and module calls"]
    Auth["Shared authentication secret<br/>Ephemeral seed and write-only version"]
    Grants["Two inline EC2 role policies<br/>One exact secret ARN each"]
  end
  Network["network · 48<br/>VPC, subnet tiers, routes and ACLs"]
  Security["security · 15<br/>Groups, rules, EC2 role and profile"]
  Database["database · 4<br/>RDS MySQL and application secret"]
  Storage["storage · 5<br/>EFS, targets, access point and policy"]
  CDN["cdn · 1<br/>CloudFront distribution"]
  Compute["compute · 10<br/>ALB, template, ASG, policies and alarms"]
  Inputs -->|AZs and subnet CIDRs| Network
  Inputs -->|database settings| Database
  Inputs -->|origin_hostname and origin_token| CDN
  Inputs -->|certificate, token, region, instance type and activation| Compute
  Network -->|vpc_id| Security
  Network -->|database_subnet_ids| Database
  Network -->|application_subnet_ids| Storage
  Security -->|RDS group ID| Database
  Security -->|EFS group ID and role_arn| Storage
  Security -->|role_name| Grants
  Database -->|application_secret_arn| Grants
  Auth -->|authentication secret ARN| Grants
  Network -->|VPC, public and application subnet IDs| Compute
  Security -->|ALB and EC2 group IDs, instance_profile_name| Compute
  Database -->|endpoint, schema and application secret ARN| Compute
  Storage -->|efs_id and access_point_id| Compute
  CDN -->|domain to site_domain| Compute
  Auth -->|auth_secret_arn| Compute
  Grants -.->|Both policies ready| Compute
  Auth -.->|Secret version ready| Compute
  classDef infra fill:#e0f2fe,stroke:#0369a1,color:#082f49
  classDef service fill:#dcfce7,stroke:#15803d,color:#14532d
  classDef rootNode fill:#fef3c7,stroke:#b45309,color:#451a03
  class Network,Security,Storage,Database infra
  class CDN,Compute service
  class Inputs,Auth,Grants rootNode
  %% Solid arrows carry configuration toward consumers. Dotted arrows show additional ordering.
  %% Compute also explicitly waits for the complete network, security, database and storage modules.
  %% The four root additions are two inline policies, one secret and one version.
```

Read solid arrows from producer to consumer. Root calls all six modules. Root variables feed four directly, while security and storage obtain their inputs from siblings through root wiring. Count labels are the additions in the active plan. The root contributes four more. Dotted arrows distinguish policy and version ordering. The compute call additionally declares whole-module dependencies on network, security, database and storage. This explains the deferred AMI read. The CDN receives the origin name independently and its domain feeds compute. The ALB DNS output is used externally. There is no Terraform edge from compute back to CDN.
