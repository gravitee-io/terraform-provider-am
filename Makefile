# Overridable environment variables consumed by the provider at runtime:
#   AM_SERVER_URL  - AM Automation API base URL
#   AM_SA_TOKEN    - bearer (service-account) token
#   AM_ORG_ID      - organization id (defaults to "DEFAULT")
#   AM_ENV_ID      - environment id  (defaults to "DEFAULT")
#
# Consumed by the acceptance tests only:
#   AM_TEST_MONGODB_HOST - MongoDB host AM reaches for a test data plane (defaults to "mongodb")
#   AM_TEST_MONGODB_PORT - its port (defaults to "27017")
#   AM_TEST_DATA_PLANE_ID - existing data plane the test domains live on (defaults to "default")
#   AM_MOCK              - "true" runs them against an in-process AM mock server instead (set by mock-tests)

AM_OAS_BRANCH ?= master
# Read through the GitHub API with the gh token: gravitee-access-management is private.
AM_OAS_DOWNLOAD = gh api -H "Accept: application/vnd.github.raw" "repos/gravitee-io/gravitee-access-management/contents/docs/automation/openapi.yaml?ref=$(AM_OAS_BRANCH)"

.PHONY: sync-oas
sync-oas: ## Download the AM Automation OAS from upstream into automation-api-oas.yaml (needs a gh login)
	$(AM_OAS_DOWNLOAD) > automation-api-oas.yaml

.PHONY: check-oas
check-oas: ## Fail when automation-api-oas.yaml differs from upstream at AM_OAS_BRANCH (needs a gh login; CircleCI runs it daily)
	@upstream=$$(mktemp) && $(AM_OAS_DOWNLOAD) > $$upstream && \
	  { diff -u automation-api-oas.yaml $$upstream || { echo "automation-api-oas.yaml differs from AM $(AM_OAS_BRANCH). Run 'make sync-oas', regenerate and commit."; exit 1; }; }

.PHONY: speakeasy
speakeasy: ## Generate the provider from automation-api-oas.yaml
	@rm -f terraform-provider-am
	@terraform fmt -recursive > /dev/null 2>&1 || true
	@$(MAKE) doc-gen
	@mv ~/.terraformrc ~/.terraformrc.keep 2>/dev/null || true
	speakeasy run --output console --skip-versioning --skip-upload-spec
	@mv ~/.terraformrc.keep ~/.terraformrc 2>/dev/null || true
	@go build

SCHEMA       := automation-api-oas.yaml
MERGED       := .speakeasy/output/computed.json
OVERLAY_FILES := \
    .speakeasy/overlays/common/oas.yaml \
    .speakeasy/overlays/common/param.yaml \
    .speakeasy/overlays/common/schema.yaml \
    .speakeasy/overlays/common/operations.yaml \
    .speakeasy/overlays/domain.yaml \
    .speakeasy/overlays/dataplane.yaml \
    .speakeasy/overlays/certificate.yaml \
    .speakeasy/overlays/identities.yaml \
    .speakeasy/overlays/reporter.yaml \
    .speakeasy/overlays/application.yaml \
    .speakeasy/overlays/client_secret.yaml

.PHONY: merge-overlays
merge-overlays: ## Apply all overlays to the raw OAS, write to .speakeasy/output/computed.json
	@mkdir -p $(dir $(MERGED))
	@cp $(SCHEMA) $(MERGED)
	@for o in $(OVERLAY_FILES); do \
		speakeasy overlay apply --schema $(MERGED) --overlay $$o --strict --out $(MERGED).tmp || exit 1; \
		mv $(MERGED).tmp $(MERGED); \
	done

.PHONY: lint
lint: merge-overlays ## Validate overlays + lint the merged OAS + check custom regions + check Terraform fmt
	@for o in $(OVERLAY_FILES); do \
		speakeasy overlay validate --overlay $$o || exit 1; \
	done
	@speakeasy lint openapi --schema $(MERGED) --max-validation-errors 0 --max-validation-warnings 0 --non-interactive
	@hack/scripts/check-gravitee-custom-regions.sh
	@terraform fmt -recursive -check || (echo "Error: Above terraform files are not properly formatted. Please run 'terraform fmt -recursive' to fix formatting issues" && exit 1)

.PHONY: unit-tests
unit-tests: ## Run unit tests (no AM instance required)
	@go test -count=1 ./internal/...

.PHONY: acceptance-tests
acceptance-tests: ## Run acceptance tests against a live AM; needs AM_SA_TOKEN (AM_SERVER_URL defaults to the local stack)
	@TF_ACC=1 go test -count=1 -v ./tests/acceptance

.PHONY: mock-tests
mock-tests: ## Run acceptance tests against an in-process AM mock server (no AM instance required)
	@AM_MOCK=true TF_ACC=1 go test -count=1 -v ./tests/acceptance

.PHONY: examples-tests
examples-tests: ## Apply the examples and use-cases on a live AM; needs AM_SA_TOKEN (AM_SERVER_URL defaults to the local stack)
	@TF_ACC=1 go test -count=1 -v ./tests/examples

.PHONY: examples-mock-tests
examples-mock-tests: ## Apply the examples and use-cases on an in-process AM mock server (no AM instance required)
	@AM_MOCK=true TF_ACC=1 go test -count=1 -v ./tests/examples

# doc-gen runs third-party code on the checkout: pinned, and given only the files it reads and writes.
DOC_GEN_IMAGE := graviteeio/doc-gen:v0.1.11@sha256:df2f106fc3e752334ac9625c5b07c7d5875b1f7e3a1a59c32cc47dd39a54b72d

.PHONY: doc-gen
doc-gen: ## Generate the registry guides (templates/guides/docgen_*.md) from .docgen/config and the use-cases
	@docker run --rm -u $$(id -u) -v ./.docgen/config:/config:ro -v ./examples:/plugin/examples:ro \
		-v ./templates/guides:/plugin/templates/guides $(DOC_GEN_IMAGE)

.PHONY: help
help: ## Display this help.
	@awk 'BEGIN {FS = ":.*##"; printf "\nUsage:\n  make \033[36m<target>\033[0m\n"} /^[a-zA-Z_0-9-]+:.*?##/ { printf "  \033[36m%-15s\033[0m %s\n", $$1, $$2 } /^##@/ { printf "\n\033[1m%s\033[0m\n", substr($$0, 5) } ' $(MAKEFILE_LIST)
