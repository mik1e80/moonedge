# Contributing

Use a compatible MoonBit 1.0.0-rc1 or newer toolchain and a native C compiler.
Run `moon update`, inspect `moon.mod`/`moon.pkg`, and use `moon ide doc` for API
discovery. Keep public concrete types in their owning public package.

Add focused regression tests for changes. Use explicit expected failures for
malformed inputs. Run the narrowest relevant `moon test path --target native`;
`moon run tools/check-key.mbtx` performs the bounded repository checks.
Do not replace selected checks with an unfiltered suite without a reason.

Before submitting, run `moon fmt`, `moon info --target native` and review generated
interface diffs. Never hand-edit `pkg.generated.mbti`. Agent-authored automation
belongs in `.mbtx`; do not add shell/Python/JavaScript application glue.
Never commit `_build`, `.mooncakes`, credentials or real device payloads.

Use cohesive commits explaining behavior and validation. Include upstream names,
licenses and copied material if applicable. Describe actual validation without
claiming production readiness or safety certification.
