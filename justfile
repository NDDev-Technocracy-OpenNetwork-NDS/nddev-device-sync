set shell := ["bash", "-euo", "pipefail", "-c"]

# Lists the source-root commands.
default:
    @just --list

# Initialize the exact public source selection.
checkout:
    git -c credential.helper= -c protocol.file.allow=never submodule update --init --recursive --jobs 2

# Preserve argument boundaries; each component owns its checks and build logic.
[positional-arguments]
component id *args:
    .tools/bin/nds-source component "$@"

# Prepares the selected local Cargo cache bindings.
cargo-cache-setup:
    python3 scripts/cargo-cache.py setup

# Checks the existing Cargo cache bindings.
cargo-cache-check:
    python3 scripts/cargo-cache.py check

# Checks owned source contracts, Rust tooling sources and documentation without compilation.
check: source-check catalog-check documentation-check
    just --fmt --check

# Validates Rust source formatting, dependency policy and unused dependencies offline.
source-check:
    cd automation && cargo fmt --all -- --check
    cd automation && cargo deny --frozen check licenses sources
    cd automation && cargo shear --locked --offline

# Validates the source catalog, Gitlinks and owned schemas.
catalog-check:
    .tools/bin/nds-source check

# Exercises compiled CLI acceptance, Clippy, Cargo cache fixtures and recursive public checkout.
test:
    cd automation && cargo nextest run --locked --profile ci
    # Binary-only package: the public contract is exercised through the CLI.
    cd automation && CARGO_BUILD_WARNINGS=deny cargo clippy --locked --all-targets
    python3 -m unittest discover -s scripts -p 'test_*.py'
    just public-checkout-check

# Run only on an execution host; source machines use its verified artifact.
build-tools:
    cd automation && cargo run --locked --release -- --root .. install-tool

# Runs the source root's complete quality contract and release build.
verify: check test
    cd automation && cargo build --locked --release

# The full check publishes the exact executable and its source/binary receipt.
source-artifact:
    mkdir -p .nddev-reports/source-tool
    cp .tools/bin/nds-source .nddev-reports/source-tool/
    .tools/bin/nds-source source-info > .nddev-reports/source-tool/source-info.json
    git rev-parse HEAD > .nddev-reports/source-tool/source-commit.txt
    cp automation/LICENSE automation/NOTICE .nddev-reports/source-tool/
    cd .nddev-reports/source-tool && sha256sum nds-source source-info.json source-commit.txt LICENSE NOTICE > SHA256SUMS

# Check the product entry points without compiling components.
documentation-check:
    test -s docs/architecture.md
    test -s docs/integration.md
    test -s docs/development.md
    test -s docs/status.md
    test -s LICENSE

# Download dependencies before the offline source check. This does not build.
setup:
    cd automation && cargo fetch --locked

# Requires initialized recursive source to match every selected Gitlink.
[group("source")]
public-checkout-check: checkout
    .tools/bin/nds-source check --initialized
