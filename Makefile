.PHONY: build zip universal run clean adhoc

build:
	@./scripts/build.sh

adhoc:
	@./scripts/build.sh --adhoc

zip:
	@./scripts/build.sh --zip

universal:
	@./scripts/build.sh --universal --zip

run: build
	@open "dist/TouchBar Studio.app"

clean:
	@rm -rf dist .build
