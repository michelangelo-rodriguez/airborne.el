EMACS ?= emacs
ISOLATED = T=$$(mktemp -d) && HOME=$$T $(EMACS) -Q --batch \
	--eval "(setq load-prefer-newer t)" -L .

.PHONY: test compile

test:
	$(ISOLATED) -l test/airborne-test.el -f ert-run-tests-batch-and-exit; \
	s=$$?; rm -rf $$T; exit $$s

# The byte code goes to a temporary directory, never beside the sources.
compile:
	T=$$(mktemp -d) && cp airborne.el test/airborne-test.el $$T && \
	HOME=$$T $(EMACS) -Q --batch -L $$T \
	--eval "(setq byte-compile-error-on-warn t)" \
	-f batch-byte-compile $$T/airborne.el $$T/airborne-test.el; \
	s=$$?; rm -rf $$T; exit $$s
