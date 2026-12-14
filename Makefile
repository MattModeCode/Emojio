APP = build/Emojio.app
CONTENTS = $(APP)/Contents
SWIFT = swiftc -module-cache-path build/cache -target $(shell uname -m)-apple-macosx13.0 -O
SIGN ?= -
.PHONY: app test zip
app: build/Emojio.icns
	mkdir -p $(CONTENTS)/MacOS $(CONTENTS)/Resources
	$(SWIFT) Sources/*.swift -o $(CONTENTS)/MacOS/Emojio
	cp Info.plist $(CONTENTS)/
	cp Data/* build/Emojio.icns $(CONTENTS)/Resources/
	codesign --force --options runtime --sign "$(SIGN)" $(APP)
	codesign --verify --strict $(APP)
build/Emojio.icns: Tools/icon.swift
	mkdir -p build
	$(SWIFT) $< -o build/icon
	build/icon
	iconutil -c icns build/Emojio.iconset
test:
	mkdir -p build
	$(SWIFT) Sources/Core.swift Tests/main.swift -o build/tests
	build/tests
zip: app
	ditto -c -k --keepParent $(APP) build/Emojio.zip
	cd build && shasum -a 256 Emojio.zip > SHA256SUMS
.PHONY: field-test
field-test:
	mkdir -p build
	$(SWIFT) -D FIELD_TEST Sources/*.swift Tests/Field.swift -o build/testField
	build/testField
