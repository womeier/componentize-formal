# componentize-formal generate wrote this from the world `w` and
# component.toml.
#
# `make` assembles the component; `make run ARGS=...` invokes the export.
#
# Everything here is derived from the world and the config -- the file
# names, the export name -- bar one assumption worth naming: that the
# module CertiRocq emits exports its function table, which is what the
# adapter links the compiled closures through. The first rule below
# checks it rather than letting instantiation fail (TODO.md#table-export).

WASM_NAME  := rocq-echo
COMPONENT  := $(WASM_NAME).comp.wasm
EXPORT     := echo
# `make run ARGS=8` invokes the export with 8.
ARGS       ?=

.PHONY: all run wit clean
all: $(COMPONENT)

run: $(COMPONENT)
	wasmtime run --invoke '$(EXPORT)($(ARGS))' $<

# The component's own view of itself, which is the world it was built with.
wit: $(COMPONENT)
	wasm-tools component wit $<

# ---------------------------------------------------------------------------
# The Rocq half.
%.vo: %.v
	rocq c $<

# impl.v implements the generated Module Type, so interface.vo comes first.
impl.vo: interface.vo

$(WASM_NAME).wasm: extraction.v impl.vo
	rocq c extraction.v

# ---------------------------------------------------------------------------
# The component half. component.wat already holds the world's type; what is
# missing is its two core modules. `wasm-tools print` round-trips the backend
# through text so `sed` can splice it in -- nothing rewrites either module.

# The adapter calls the compiled closures through the backend's table, so the
# export has to be there. A CertiRocq predating it fails here, with the reason,
# rather than at instantiation time with a message about a missing export.
$(COMPONENT): $(WASM_NAME).wasm adapter.wat component.wat
	@wasm-tools parse $(WASM_NAME).wasm -t \
	  | grep -q '(export "table"' \
	  || { echo 'error: this CertiRocq does not export its function table'; \
	       echo '       as "table", which the adapter links the compiled'; \
	       echo '       closures through. Move the CertiRocq you build against'; \
	       echo '       forward -- see TODO.md#table-export.'; \
	       exit 1; }
	wasm-tools print $(WASM_NAME).wasm \
	  | sed '1s|^(module|(core module $$rocq|' > linked-rocq.wat
	sed -n '/^(module/,$$p' adapter.wat \
	  | sed '1s|^(module|(core module $$adapter|' > linked-adapter.wat
	sed -e '/@BACKEND@/r linked-rocq.wat' -e '/@BACKEND@/d' \
	    -e '/@ADAPTER@/r linked-adapter.wat' -e '/@ADAPTER@/d' \
	    component.wat > linked.wat
	wasm-tools parse linked.wat -o $@

clean:
	rm -f *.wasm linked*.wat *.vo *.vok *.vos *.glob .*.aux *.ir
