# As pr2bar's own workflow does.
cd rust
cargo install tauri-cli --version "^2" --locked
cd crates/pr2bar
mkdir -p dist   # tauri wants it there before build.rs, which fills it, runs
cargo tauri build --bundles "$KIND"
cp ../../target/release/bundle/"$KIND"/*."$KIND" "$OUT/"
