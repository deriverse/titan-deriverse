# Titan integration template — developer entry points.
#
#   make build-program   run anchor build for the route program
#   make check-structure lib tests + scorecard assertion + enum parity
#   make test-example   reference (Raydium) suite — must be green / skipped
#   make test-venue      YOUR venue's suite (red until you implement YourVenue)
#   make scorecard       print the integration scorecard only
#   make venue-test T=x  re-run a single venue test with full output
#   make dump-programs   fetch the on-chain program binaries the sim tests load
#
# Each phase reports one of:
#   ok       ran and passed
#   skipped  could not run — missing SOLANA_RPC_URL (and/or program dumps / a
#            built on-chain program); nothing was actually exercised
#   red      ran and failed (your venue isn't implemented / is wrong)
#   FAILED   a check that must always pass broke (the reference is broken)
#
# To actually run the RPC-gated tests:
#   export SOLANA_RPC_URL=https://...   &&   make build-program   &&   make dump-programs
#   make test-example
#   make test-venue                 (VENUE_LOG=1 for the full failure log)

RAYDIUM := 675kPX9MHTjS2zt1qfr1NYHuzeLXfQM9H24wFSUt1Mp8
SPL_CALC_1 := sspUE1vrh7xRoXxGsg7vR1zde2WdGtJRbyK9uRumBDy
SPL_CALC_2 := ssmbu3KZxgonUtjEMCKspZzxvUQCxAFnyh1rcHUeEDo
DERIVERSE := DRVSpZ2YUYYKgZP8XtLhAGtT1zYSCKzeHfb4DgRnrgqD
PROGRAMS := $(RAYDIUM) $(SPL_CALC_1) $(SPL_CALC_2) $(DERIVERSE)

DUMP_URL := $(if $(SOLANA_RPC_URL),$(SOLANA_RPC_URL),m)

PROGRAM := --manifest-path program-template/Cargo.toml
RELEASE_PROFILE := --release
# Used only for the construction allocation guard. Quote-speed runs in release.
ASSERT_PROFILE := --profile release-debug
SCORECARD = cargo test --quiet $(RELEASE_PROFILE) --test scorecard -- --nocapture 2>/dev/null | sed -n '/^====/,/^====/p'

.PHONY: build-program check-structure test-example test-venue scorecard dump-programs \
        venue-test _unit-phase _example-sim-phase _venue-phase

# --- always-on checks (no RPC): unit tests, scorecard assertion, enum parity ---
_unit-phase:
	@mkdir -p target
	@printf '\n================ Titan structural checks ====================\n\n'
	@printf '  %-24s  %-8s  %s\n' 'Check' 'Status' 'Detail'
	@printf '  %-24s  %-8s  %s\n' '------------------------' '--------' '----------------------------------------'
	@log=target/log-unit.txt; \
		if cargo test --quiet $(RELEASE_PROFILE) --lib --test scorecard >$$log 2>&1 \
			&& cargo test --quiet $(PROGRAM) --release --lib --test venue_parity >>$$log 2>&1; \
		then st=ok; dt='lib tests + scorecard + enum parity'; \
		else st=FAILED; dt='see log below'; fi; \
		printf '  %-24s  %-8s  %s\n' 'Unit + structure' "$$st" "$$dt"; \
		if [ $$st = FAILED ]; then echo; cat $$log; exit 1; fi

# --- reference (Raydium) simulations: need RPC + program dumps -----------------
# These MUST be green when run, hence FAILED (not red) and abort on failure.
_example-sim-phase:
	@mkdir -p target
	@printf '\n================ Titan example checks =======================\n\n'
	@printf '  %-24s  %-8s  %s\n' 'Check' 'Status' 'Detail'
	@printf '  %-24s  %-8s  %s\n' '------------------------' '--------' '----------------------------------------'
	@log=target/log-ex-off.txt; \
		cargo test  $(RELEASE_PROFILE) --test example -- --skip construction --nocapture >$$log 2>&1; rc1=$$?; \
		cargo test  $(ASSERT_PROFILE) --test example -- construction --nocapture >>$$log 2>&1; rc2=$$?; \
		cargo test  $(RELEASE_PROFILE) --test venue_creation -- --nocapture >>$$log 2>&1; rc3=$$?; \
		if [ $$rc1 -ne 0 ] || [ $$rc2 -ne 0 ] || [ $$rc3 -ne 0 ]; then st=FAILED; dt='see log below'; \
		elif grep -q 'SKIP' $$log; then st=skipped; dt='set SOLANA_RPC_URL'; \
		else st=ok; dt='example suite passed'; fi; \
		printf '  %-24s  %-8s  %s\n' 'Off-chain' "$$st" "$$dt"; \
		if [ $$st = FAILED ]; then echo; cat $$log; exit 1; fi
	@log=target/log-ex-prog.txt; \
		cargo test --quiet $(PROGRAM) --release --test example_route -- --nocapture >$$log 2>&1; rc=$$?; \
		if [ $$rc -ne 0 ]; then st=FAILED; dt='see log below'; \
		elif grep -q 'SKIP' $$log; then st=skipped; dt='needs fresh anchor build + RPC + dumps'; \
		else st=ok; dt='route suite passed'; fi; \
		printf '  %-24s  %-8s  %s\n' 'On-chain program' "$$st" "$$dt"; \
		if [ $$st = FAILED ]; then echo; cat $$log; exit 1; fi

# --- your venue: red until implemented; skips without RPC ----------------------
# A venue failure is expected work-in-progress, so it reports "red" and does NOT
# abort — the scorecard still prints. Each sub-suite gets its own row and its own
# log, a red row names the tests that failed, and the panic messages are printed
# underneath. VENUE_LOG=1 dumps the whole log instead of just the panics.
_venue-phase:
	@mkdir -p target
	@printf '\n================ Titan venue checks =========================\n\n'
	@printf '  %-24s  %-8s  %s\n' 'Check' 'Status' 'Detail'
	@printf '  %-24s  %-8s  %s\n' '------------------------' '--------' '----------------------------------------'
	@row() { \
		label=$$1; rc=$$2; log=$$3; skipmsg=$$4; \
		if [ $$rc -ne 0 ]; then \
			st=red; \
			dt=$$(sed -n '/^failures:$$/,$$p' $$log | grep -E '^    [A-Za-z0-9_:]+$$' \
				| sort -u | tr -d ' ' | paste -sd, -); \
			if [ -z "$$dt" ]; then dt="did not build - see $$log"; fi; \
		elif grep -q SKIP $$log; then st=skipped; dt=$$skipmsg; \
		else st=ok; dt=$$(sed -n 's/^test result: //p' $$log | head -1); fi; \
		printf '  %-24s  %-8s  %s\n' "$$label" "$$st" "$$dt"; \
	}; \
	q=target/log-venue-quote.txt; c=target/log-venue-construct.txt; \
	n=target/log-venue-creation.txt; p=target/log-venue-prog.txt; \
	cargo test $(RELEASE_PROFILE) --test your_venue -- --skip construction --nocapture >$$q 2>&1; rc1=$$?; \
	cargo test $(ASSERT_PROFILE) --test your_venue -- construction --nocapture >$$c 2>&1; rc2=$$?; \
	cargo test $(RELEASE_PROFILE) --test your_venue_creation -- --nocapture >$$n 2>&1; rc3=$$?; \
	cargo test --quiet $(PROGRAM) --release --test your_venue_route -- --nocapture >$$p 2>&1; rc4=$$?; \
	cat $$q $$c $$n >target/log-venue-off.txt; \
	row 'Off-chain quote' $$rc1 $$q 'set SOLANA_RPC_URL'; \
	row 'Off-chain construction' $$rc2 $$c 'set SOLANA_RPC_URL'; \
	row 'Off-chain creation' $$rc3 $$n 'set SOLANA_RPC_URL'; \
	row 'On-chain program' $$rc4 $$p 'needs fresh anchor build + RPC + dumps'; \
	if [ $$rc1 -ne 0 ] || [ $$rc2 -ne 0 ] || [ $$rc3 -ne 0 ] || [ $$rc4 -ne 0 ]; then \
		printf '\n  -- why it is red -----------------------------------------\n\n'; \
		for l in $$q $$c $$n $$p; do \
			if [ -n "$$VENUE_LOG" ]; then cat $$l; \
			else sed -n '/^thread /,/^note: /p' $$l; fi; \
		done; \
		printf '  logs: %s\n' "$$q $$c $$n $$p"; \
		printf '  re-run one: make venue-test T=<name> [TEST_SEED=<u64>]\n'; \
		printf '  full output: VENUE_LOG=1 make test-venue\n\n'; \
	fi

# --- public targets -----------------------------------------------------------
# --ignore-keys: the declared T1TAN program id has no local keypair; anchor's
# randomly generated target/deploy keypair would otherwise trigger a mismatch warning.
build-program:
	@cd program-template && anchor build --ignore-keys

check-structure: _unit-phase

test-example: _example-sim-phase
	@echo
	@SCORECARD_SECTION=example $(SCORECARD)

test-venue: _venue-phase
	@echo
	@SCORECARD_SECTION=venue $(SCORECARD)

scorecard:
	@SCORECARD_SECTION=both $(SCORECARD)

# Re-run one venue test with full output, e.g. make venue-test T=mean_value_theorem
# TEST_SEED=<u64> pins the sampling RNG. `construction` is the one test that wants
# ASSERT_PROFILE, so pass PROFILE='$(ASSERT_PROFILE)' for it.
PROFILE ?= $(RELEASE_PROFILE)
venue-test:
	@test -n "$(T)" || { echo 'usage: make venue-test T=<test name>'; exit 1; }
	cargo test $(PROFILE) --test your_venue -- $(T) --nocapture

# Dump each program binary into programs/ if it isn't already there. Requires the
# `solana` CLI on PATH.
dump-programs:
	@mkdir -p programs
	@for p in $(PROGRAMS); do \
		if [ -f programs/$$p.so ]; then \
			echo "have programs/$$p.so"; \
		else \
			echo "dumping $$p from $(DUMP_URL)"; \
			solana program dump -u $(DUMP_URL) $$p programs/$$p.so; \
		fi; \
	done
