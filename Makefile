.PHONY: down up status

down:
	./scripts/down.sh

up:
	./scripts/up.sh

status:
	@echo "== App Runner =="; aws apprunner list-services \
	  --query "ServiceSummaryList[?starts_with(ServiceName,'roomba-')].[ServiceName,Status]" --output table
	@echo "== Worker =="; aws ecs describe-services --cluster roomba-prod --services roomba-worker-prod \
	  --query "services[0].{name:serviceName,desired:desiredCount,running:runningCount}" --output table
	@echo "== Reaper schedule =="; aws scheduler get-schedule --name roomba-reaper-prod \
	  --group-name default --query "State" --output text
