.PHONY: help validate deploy update delete describe logs tail-logs query-logs status events outputs

# Configuration
STACK_NAME ?= route53-resolver-logs
TEMPLATE_FILE = route53-resolver-logs.yml
VPC_ID ?= vpc-0e7e4017a8fa7b21c
RETENTION_DAYS ?= 14
REGION ?= us-east-1

help: ## Display this help message
	@echo "Route53 Resolver Query Logging Stack Management"
	@echo ""
	@echo "Usage: make [target]"
	@echo ""
	@echo "Targets:"
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-20s %s\n", $$1, $$2}'

validate: ## Validate CloudFormation template
	@echo "Validating template..."
	aws cloudformation validate-template \
		--template-body file://$(TEMPLATE_FILE) \
		--region $(REGION)

deploy: validate ## Deploy the CloudFormation stack (initial deployment)
	@echo "Deploying stack $(STACK_NAME)..."
	aws cloudformation create-stack \
		--stack-name $(STACK_NAME) \
		--template-body file://$(TEMPLATE_FILE) \
		--parameters \
			ParameterKey=VpcId,ParameterValue=$(VPC_ID) \
			ParameterKey=RetentionInDays,ParameterValue=$(RETENTION_DAYS) \
		--region $(REGION) \
		--capabilities CAPABILITY_IAM
	@echo "Waiting for stack creation to complete..."
	aws cloudformation wait stack-create-complete \
		--stack-name $(STACK_NAME) \
		--region $(REGION)
	@echo "Stack deployed successfully!"

update: validate ## Update existing CloudFormation stack
	@echo "Updating stack $(STACK_NAME)..."
	aws cloudformation update-stack \
		--stack-name $(STACK_NAME) \
		--template-body file://$(TEMPLATE_FILE) \
		--parameters \
			ParameterKey=VpcId,ParameterValue=$(VPC_ID) \
			ParameterKey=RetentionInDays,ParameterValue=$(RETENTION_DAYS) \
		--region $(REGION) \
		--capabilities CAPABILITY_IAM
	@echo "Waiting for stack update to complete..."
	aws cloudformation wait stack-update-complete \
		--stack-name $(STACK_NAME) \
		--region $(REGION)
	@echo "Stack updated successfully!"

delete: ## Delete the CloudFormation stack
	@echo "Deleting stack $(STACK_NAME)..."
	@read -p "Are you sure you want to delete the stack? [y/N] " -n 1 -r; \
	echo; \
	if [[ $$REPLY =~ ^[Yy]$$ ]]; then \
		aws cloudformation delete-stack \
			--stack-name $(STACK_NAME) \
			--region $(REGION); \
		echo "Waiting for stack deletion to complete..."; \
		aws cloudformation wait stack-delete-complete \
			--stack-name $(STACK_NAME) \
			--region $(REGION); \
		echo "Stack deleted successfully!"; \
	else \
		echo "Deletion cancelled."; \
	fi

status: ## Show stack status
	@aws cloudformation describe-stacks \
		--stack-name $(STACK_NAME) \
		--region $(REGION) \
		--query 'Stacks[0].StackStatus' \
		--output text 2>/dev/null || echo "Stack does not exist"

describe: ## Describe the stack
	@aws cloudformation describe-stacks \
		--stack-name $(STACK_NAME) \
		--region $(REGION)

events: ## Show recent stack events
	@aws cloudformation describe-stack-events \
		--stack-name $(STACK_NAME) \
		--region $(REGION) \
		--max-items 20

outputs: ## Show stack outputs
	@aws cloudformation describe-stacks \
		--stack-name $(STACK_NAME) \
		--region $(REGION) \
		--query 'Stacks[0].Outputs'

get-log-group: ## Get the CloudWatch log group name
	@aws cloudformation describe-stack-resources \
		--stack-name $(STACK_NAME) \
		--region $(REGION) \
		--query 'StackResources[?ResourceType==`AWS::Logs::LogGroup`].PhysicalResourceId' \
		--output text

tail-logs: ## Tail CloudWatch logs in real-time
	@LOG_GROUP=$$(make get-log-group); \
	echo "Tailing logs from $$LOG_GROUP..."; \
	aws logs tail $$LOG_GROUP --follow --region $(REGION)

logs: ## View recent CloudWatch logs (last 1 hour)
	@LOG_GROUP=$$(make get-log-group); \
	echo "Fetching logs from $$LOG_GROUP..."; \
	aws logs tail $$LOG_GROUP --since 1h --region $(REGION)

query-logs: ## Run a CloudWatch Insights query (requires QUERY variable)
	@if [ -z "$(QUERY)" ]; then \
		echo "Error: QUERY variable is required"; \
		echo "Example: make query-logs QUERY='fields @timestamp, query_name | limit 20'"; \
		exit 1; \
	fi
	@LOG_GROUP=$$(make get-log-group); \
	START_TIME=$$(date -u -v-1H +%s); \
	END_TIME=$$(date -u +%s); \
	QUERY_ID=$$(aws logs start-query \
		--log-group-name $$LOG_GROUP \
		--start-time $$START_TIME \
		--end-time $$END_TIME \
		--query-string "$(QUERY)" \
		--region $(REGION) \
		--query 'queryId' \
		--output text); \
	echo "Query ID: $$QUERY_ID"; \
	echo "Waiting for results..."; \
	sleep 3; \
	aws logs get-query-results \
		--query-id $$QUERY_ID \
		--region $(REGION)
