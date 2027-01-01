// Run by `make test`: the same cases as update.rs in quietbox-desktop.
for (a, b) in [("v0.4-testing", "0.3.0-testing"), ("0.10", "0.9"), ("v0.3", "0.3.0-testing"), ("v0.3.1-testing", "0.3.0"), ("1", "0.9.9")] {
    precondition(Version.isNewer(a, than: b) && !Version.isNewer(b, than: a), "\(a) \(b)")
}
for (a, b) in [("v0.3-testing", "0.3.0-testing"), ("v0.3", "0.3.0"), ("", "0.3.0"), ("new", "0.3.0"), ("v0.x", "0.3.0"), ("v9", "?")] {
    precondition(!Version.isNewer(a, than: b), "\(a) \(b)")
}
print("version-check: ok")
