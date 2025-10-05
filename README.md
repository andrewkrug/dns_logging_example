# Route53 Resolver Query Logging

DNS logging infrastructure for security monitoring and threat detection using AWS Route53 Resolver Query Logs.

## Overview

This CloudFormation stack enables DNS query logging for a VPC, sending all DNS queries to CloudWatch Logs for security analysis, threat hunting, and compliance monitoring.

**Security Use Cases:**
- DNS exfiltration detection
- Command and control (C2) communication detection
- Domain generation algorithm (DGA) analysis
- Malware beaconing detection
- Data loss prevention (DLP) monitoring
- Compliance and audit logging

## Prerequisites

- AWS CLI configured with appropriate credentials
- Permissions to create CloudFormation stacks, CloudWatch Log Groups, and Route53 Resolver configurations
- Valid VPC ID for logging configuration

## Quick Start

### Deploy the Stack

```bash
# Deploy with default settings
make deploy

# Deploy with custom VPC and retention
make deploy VPC_ID=vpc-1234567890abcdef RETENTION_DAYS=30
```

### View Logs

```bash
# Tail logs in real-time
make tail-logs

# View last hour of logs
make logs
```

## Makefile Commands

| Command | Description |
|---------|-------------|
| `make help` | Display all available commands |
| `make validate` | Validate CloudFormation template |
| `make deploy` | Deploy stack (initial deployment) |
| `make update` | Update existing stack |
| `make delete` | Delete stack (with confirmation) |
| `make status` | Show current stack status |
| `make describe` | Describe stack details |
| `make events` | Show recent stack events |
| `make outputs` | Show stack outputs |
| `make get-log-group` | Get CloudWatch log group name |
| `make tail-logs` | Tail logs in real-time |
| `make logs` | View recent logs (last 1 hour) |
| `make query-logs` | Run CloudWatch Insights query |

### Configuration Variables

```bash
STACK_NAME      # Stack name (default: route53-resolver-logs)
VPC_ID          # VPC to monitor (default: vpc-0e7e4017a8fa7b21c)
RETENTION_DAYS  # Log retention period (default: 14)
REGION          # AWS region (default: us-east-1)
```

## DNS Log Format

Route53 Resolver logs contain the following fields:

```json
{
  "version": "1.100000",
  "account_id": "123456789012",
  "region": "us-east-1",
  "vpc_id": "vpc-1234567890abcdef",
  "query_timestamp": "2023-10-05T14:30:00Z",
  "query_name": "example.com.",
  "query_type": "A",
  "query_class": "IN",
  "rcode": "NOERROR",
  "answers": [{"Rdata": "93.184.216.34", "Type": "A", "Class": "IN"}],
  "srcaddr": "10.0.1.5",
  "srcport": "52841",
  "transport": "UDP",
  "srcids": {"instance": "i-0abcd1234efgh5678"}
}
```

## Security Analysis Queries

### Threat Detection

#### 1. Detect Potential DNS Tunneling (High Query Volume)

```bash
make query-logs QUERY='fields @timestamp, srcaddr, query_name | stats count() as query_count by srcaddr, query_name | filter query_count > 100 | sort query_count desc'
```

**Detection Logic:** Identifies sources making excessive queries to specific domains, indicating possible DNS tunneling or exfiltration.

#### 2. Identify Suspicious TLD Usage

```bash
make query-logs QUERY='fields @timestamp, srcaddr, query_name | filter query_name like /\.(tk|ml|ga|cf|gq|pw|cc|info|top)\.$/ | stats count() by query_name | sort count desc'
```

**Detection Logic:** Detects queries to domains with TLDs commonly associated with malicious activity.

#### 3. Detect Long Domain Names (Potential Exfiltration)

```bash
make query-logs QUERY='fields @timestamp, srcaddr, query_name, strlen(query_name) as length | filter length > 50 | sort length desc | limit 50'
```

**Detection Logic:** Long domain names may indicate data exfiltration through DNS queries.

#### 4. NXDOMAIN Analysis (Potential DGA Activity)

```bash
make query-logs QUERY='fields @timestamp, srcaddr, query_name | filter rcode = "NXDOMAIN" | stats count() as failed_lookups by srcaddr | filter failed_lookups > 50 | sort failed_lookups desc'
```

**Detection Logic:** High NXDOMAIN rates suggest domain generation algorithms used by malware.

#### 5. Queries to Known Malicious Domains

```bash
make query-logs QUERY='fields @timestamp, srcaddr, srcids.instance, query_name | filter query_name in ["evil.com.", "badactor.net.", "malware-c2.org."] | limit 100'
```

**Detection Logic:** Direct matches against known IOCs (Indicators of Compromise).

### Traffic Analysis

#### 6. Top Queried Domains

```bash
make query-logs QUERY='fields query_name | stats count() as hits by query_name | sort hits desc | limit 20'
```

**Use Case:** Baseline normal DNS behavior and identify anomalies.

#### 7. Query Volume by Source IP

```bash
make query-logs QUERY='fields srcaddr | stats count() as query_count by srcaddr | sort query_count desc | limit 20'
```

**Use Case:** Identify hosts with abnormal query patterns.

#### 8. DNS Query Types Distribution

```bash
make query-logs QUERY='fields query_type | stats count() as total by query_type | sort total desc'
```

**Use Case:** Unusual query types (e.g., TXT records) may indicate C2 communication.

#### 9. Queries to Dynamic DNS Providers

```bash
make query-logs QUERY='fields @timestamp, srcaddr, query_name | filter query_name like /\.(ddns|duckdns|no-ip|dynu)\./| limit 100'
```

**Detection Logic:** Dynamic DNS services are commonly used by attackers for C2 infrastructure.

#### 10. Recently Registered Domains (Requires External Enrichment)

```bash
make query-logs QUERY='fields @timestamp, query_name, srcaddr | filter query_name not like /\.(com|net|org|gov|edu|amazonaws\.com)\.$/ | stats count() by query_name'
```

**Detection Logic:** New or unusual domains may indicate phishing or malware campaigns.

### Behavioral Analysis

#### 11. Queries During Off-Hours

```bash
make query-logs QUERY='fields @timestamp, srcaddr, query_name | filter @timestamp >= "2025-10-05T00:00:00" and @timestamp < "2025-10-05T06:00:00" | stats count() by srcaddr | sort count desc'
```

**Detection Logic:** Unusual activity outside business hours may indicate compromise.

#### 12. First-Time Domain Queries

```bash
make query-logs QUERY='fields @timestamp, query_name, srcaddr | filter @timestamp > ago(1h) | stats count() by query_name | filter count = 1'
```

**Detection Logic:** Brand new domains seen for the first time in your environment.

#### 13. Instance-Level DNS Activity

```bash
make query-logs QUERY='fields @timestamp, srcids.instance, query_name | filter srcids.instance = "i-0abcd1234efgh5678" | stats count() by query_name | sort count desc'
```

**Use Case:** Investigate specific instances flagged by other security tools.

### Response Code Analysis

#### 14. DNS Resolution Failures by Domain

```bash
make query-logs QUERY='fields query_name, rcode | filter rcode != "NOERROR" | stats count() as failures by query_name, rcode | sort failures desc | limit 50'
```

**Detection Logic:** Persistent failures may indicate misconfigurations or blocked malicious domains.

#### 15. SERVFAIL Errors (Infrastructure Issues)

```bash
make query-logs QUERY='fields @timestamp, query_name, srcaddr | filter rcode = "SERVFAIL" | limit 100'
```

**Detection Logic:** Server failures may indicate DNS infrastructure attacks or misconfigurations.

## Advanced Query Examples

### Time-Based Correlation

```bash
# Query with specific time range
LOG_GROUP=$(make get-log-group)
START_TIME=$(date -u -v-24H +%s)
END_TIME=$(date -u +%s)

aws logs start-query \
  --log-group-name $LOG_GROUP \
  --start-time $START_TIME \
  --end-time $END_TIME \
  --query-string 'fields @timestamp, query_name, srcaddr | filter rcode = "NXDOMAIN"' \
  --region us-east-1
```

### Export Results for SIEM Integration

```bash
# Export query results to JSON
make query-logs QUERY='fields @timestamp, query_name, srcaddr, rcode | limit 1000' > dns_events.json
```

## Integration with Security Tools

### Exporting to Athena

For long-term analysis and correlation with other logs, consider:

1. Configure CloudWatch Logs export to S3
2. Create Athena table over the S3 data
3. Join with VPC Flow Logs for network correlation

### SIEM Integration

- **Splunk**: Use CloudWatch Logs input
- **Elastic**: Configure Filebeat with CloudWatch input
- **Datadog**: Native CloudWatch Logs integration

### Automated Alerting

Create CloudWatch Metric Filters for real-time alerts:

```bash
# Example: Alert on high NXDOMAIN rate
aws logs put-metric-filter \
  --log-group-name /aws/route53/resolver/logs \
  --filter-name HighNXDOMAINRate \
  --filter-pattern '[version, account_id, region, vpc_id, query_timestamp, query_name, query_type, query_class, rcode=NXDOMAIN, ...]' \
  --metric-transformations \
    metricName=NXDOMAINCount,metricNamespace=DNSSecurity,metricValue=1
```

## Security Best Practices

1. **Retention Policies**: Balance cost with compliance requirements (default 14 days)
2. **Access Controls**: Restrict CloudWatch Logs access using IAM policies
3. **Encryption**: Enable CloudWatch Logs encryption with KMS
4. **Monitoring**: Set up CloudWatch Alarms for suspicious patterns
5. **Regular Review**: Periodically analyze baseline behavior and update detection rules

## Cost Considerations

- **CloudWatch Logs Ingestion**: ~$0.50 per GB ingested
- **CloudWatch Logs Storage**: ~$0.03 per GB per month
- **Route53 Resolver Query Logging**: ~$0.40 per million queries

**Estimate**: A VPC with 1M DNS queries/day ≈ $12-15/month

## Troubleshooting

### Stack fails to create

```bash
# Check stack events
make events

# Verify VPC ID exists
aws ec2 describe-vpcs --vpc-ids vpc-1234567890abcdef
```

### No logs appearing

```bash
# Verify logging association
aws route53resolver list-resolver-query-log-config-associations

# Check log group exists
make get-log-group
```

### Query timeout errors

- Reduce time range
- Add more specific filters
- Use `limit` clause to reduce result set

## References

- [Route53 Resolver Query Logging Documentation](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/resolver-query-logs.html)
- [CloudWatch Logs Insights Query Syntax](https://docs.aws.amazon.com/AmazonCloudWatch/latest/logs/CWL_QuerySyntax.html)
- [AWS DNS Firewall](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/resolver-dns-firewall.html)

## License

This project is provided as-is for security monitoring purposes.
