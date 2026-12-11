.PHONY: build zip run clean adhoc

build:
	@./scripts/build.sh

adhoc:
	@./scripts/build.sh --adhoc

zip:
	@./scripts/build.sh --zip

run: build
	@open "dist/TouchBar Studio.app"

clean:
	@rm -rf dist .build
