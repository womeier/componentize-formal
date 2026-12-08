# The dependency tree under wit/deps is fetched, not hand-copied: `make fetch`
# restores exactly what wkg.lock names, so nothing here is a judgement call
# about which upstream files are needed. The echo example uses manual glue.

.PHONY: all check-wit fetch update clean echo serve
all: check-wit

ADDR ?= 127.0.0.1:8080
GENERATOR ?= componentize-formal
echo:
	$(GENERATOR) generate --config echo/native/component.toml
	$(MAKE) -C echo/native
	mkdir -p echo/target/wit/deps/http
	cp wit/*.wit echo/target/wit/deps/http/
	cp -r wit/deps/* echo/native/wit/deps/* echo/target/wit/deps/
	cp echo/handler.wit echo/target/wit/
	wasm-tools component embed echo/target/wit echo/handler.wat -o echo/target/core.wasm
	wasm-tools component new echo/target/core.wasm -o echo/target/handler.wasm
	wac plug --plug echo/native/rocq-echo.comp.wasm echo/target/handler.wasm -o echo/target/json-echo.component.wasm
	wasm-tools validate echo/target/json-echo.component.wasm

serve: echo
	wasmtime serve -S cli --addr $(ADDR) echo/target/json-echo.component.wasm

.PHONY: check-echo-proof
check-echo-proof: echo
	rocq compile -Q echo/native "" -Q proof EchoChecks proof/Utf8.v
	rocq compile -Q proof EchoChecks proof/EchoCapacity.v
	rocq compile -Q echo/target EchoArtifact -Q proof EchoChecks proof/EchoClosure.v
	rocq check -silent -Q echo/native "" -Q echo/target EchoArtifact -Q proof EchoChecks EchoChecks.Utf8 EchoChecks.EchoCapacity EchoChecks.EchoClosure

# The one thing that can be checked without a network: that what is on disk
# resolves, and which packages at which versions it resolves to. Derived from
# the resolution rather than echoed, so a dependency silently moving shows up
# as a changed line. `checks/smoke.py` holds this output to the letter.
check-wit:
	@wasm-tools component wit wit \
	  | sed -n 's/^package \([^ ;{]*\).*/vendored: \1/p' \
	  | sort

# Needs a network, so it is never run by a check. `fetch` restores the
# versions wkg.lock pins; `update` is the deliberate act of moving them, and
# rewrites the lock.
fetch:
	wkg wit fetch

update:
	wkg wit update

clean:
	rm -rf wit/deps
