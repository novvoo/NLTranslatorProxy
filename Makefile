.PHONY: build run clean install

build:
	swift build -c release

run:
	swift run

clean:
	swift package clean

install: build
	cp .build/release/NLTranslatorProxy /usr/local/bin/

test:
	@echo "Testing translation service..."
	@curl -X POST http://localhost:8765/translate \
		-H "Content-Type: application/json" \
		-d '{"text":"Hello, world!","sourceLanguage":"en","targetLanguage":"zh-Hans"}'
