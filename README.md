# dduan-TOMLDecoder

A fork of [dduan/TOMLDecoder](https://github.com/dduan/TOMLDecoder) 0.4.5: its API over rule.codes' packages. Not affiliated with dduan.

The original is the work of dduan, under the MIT licence, and is available at the link above. Its code in this fork keeps that licence and its notice (`LICENSE-MIT`). rule.codes' own code is under the AGPL 3.0 only, so the package as a whole is under the AGPL 3.0 (`LICENSE`), or under the [commercial licence](https://rule.codes/licence), which is not on sale yet.

The API of Daniel Duan's [TOMLDecoder](https://github.com/dduan/TOMLDecoder) 0.4.5, over rule.codes.

Code that is written against the original builds against this package when its manifest changes the lines below. The module is still `TOMLDecoder`, and the original's own tests pass against it.

| The original's name | What gives it here |
|---|---|
| `TOMLTable`, `TOMLArray` and the reading of text | the reader of rule.codes' [toml](https://github.com/rule-codes/toml), which gives each value its place in the text; a value at fault throws when it is asked for, as in the original |
| `OffsetDateTime`, `LocalDateTime`, `LocalDate`, `LocalTime` | the original's code, filled from the dates and times of rule.codes' [calendar](https://github.com/rule-codes/calendar) and [ietf-rfc-3339](https://github.com/rule-codes/ietf-rfc-3339) |
| `TOMLDecoder` with its strategies, `TOMLError` | the original's code: which types a value may become, and with which error, is its own choice |

```swift
// The original
.package(url: "https://github.com/dduan/TOMLDecoder", from: "0.4.5")
.product(name: "TOMLDecoder", package: "TOMLDecoder")

// This fork
.package(url: "https://github.com/rule-forks/dduan-TOMLDecoder", branch: "main")
.product(name: "TOMLDecoder", package: "dduan-TOMLDecoder")
```

On Apple platforms the manifest also declares at least version 27 for each platform it builds for, because this package does:

```swift
platforms: [.macOS("27.0"), .iOS("27.0")]
```

SwiftPM names a package by the last part of its URL, so the `package:` name changes in every product the manifest takes from it. A target that takes the original by the name `"TOMLDecoder"` alone also changes to `.product(…)` as above: SwiftPM accepts the short name only where the package has the product's name.

Where another dependency still takes the original, the root package also sets a mirror, with the original's URL exactly as that dependency writes it:

```sh
swift package config set-mirror --original https://github.com/dduan/TOMLDecoder --mirror https://github.com/rule-forks/dduan-TOMLDecoder
```

This works for a dependency that writes `.product(name: "TOMLDecoder", package: "TOMLDecoder")`. It does not work for one that writes `"TOMLDecoder"` alone, because SwiftPM then finds no package of that name; that dependency must change its manifest first. Without a mirror SwiftPM refuses two packages with the same module.

On Apple platforms a mirror helps only where the package that takes the original declares version 27 too: SwiftPM refuses a package that depends on one with a higher minimum version than its own. Most libraries declare a lower one, and such a library needs a fork of its own before it can stand beside this one there. Linux has no such limit.

Name the branch `main`: there are no version tags until rule.codes' packages have theirs. It builds with Swift 6.4 for Linux and for macOS, iOS, tvOS, watchOS and visionOS 27.

The original's benchmarks, scripts and Bazel files are not here.

No rule.codes package depends on this one.

## What differs from TOMLDecoder 0.4.5

- Text that TOML 1.0 forbids and the original accepts is refused here: `[[a]]`, `[[a.b]]` or a longer header that adds to an array or a table written inline, as in `a = [{ b = 1 }]` or `a = { b = 1 }`. A time with a zone and no date, such as `07:32:00Z`, is no value here; the original reads it as a local time when `exactMatch` is false.
- The words of an error message are others. For a string that is never closed the message names the line where the text ends, and the original the line where the string starts. In text with more than one fault the message can name another fault, with the line of that one. Where the original names line 0 or no line for a string at fault, the line of the value stands here.

No test of the original reaches these differences. `Comparison Tests` gives both the same 4,000 documents from a stated seed and finds no other.

## Notice

The names, the tests, the documentation and the code marked above as the original's are the TOMLDecoder contributors', under the MIT licence in `LICENSE-MIT`.

## License

- rule.codes' own code: the AGPL 3.0 only (`LICENSE`), or the [commercial licence](https://rule.codes/licence), which is not on sale yet.
- The original's code: the MIT licence (`LICENSE-MIT`).
