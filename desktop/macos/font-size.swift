#!/usr/bin/swift
import AppKit
import CoreFoundation

// The 14 pt reading-size preset on macOS 26 has different names in these two domains.
let pointSize: CGFloat = 14
let readingCategory = "L"
let contentCategory = "UICTContentSizeCategoryXL"
typealias Profile = [String: Any]

struct FontError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// Resize the font archive in each Terminal profile without resolving its font name.
func terminalProfiles(_ profiles: [String: Profile]) throws -> [String: Profile] {
    var result = profiles
    for (name, profile) in profiles {
        guard let stored = profile["Font"] else {
            let font = NSFont.userFixedPitchFont(ofSize: pointSize) ?? NSFont.monospacedSystemFont(ofSize: pointSize, weight: .regular)
            result[name]?["Font"] = try NSKeyedArchiver.archivedData(withRootObject: font, requiringSecureCoding: true)
            continue
        }
        // Keep the archived face and traits, even if this Mac substitutes a different installed font.
        guard let data = stored as? Data,
              var archive = try PropertyListSerialization.propertyList(from: data, format: nil) as? Profile,
              archive["$archiver"] as? String == "NSKeyedArchiver",
              var objects = archive["$objects"] as? [Any] else {
            throw FontError("Cannot read the font archive in Terminal profile \(name).")
        }
        let fonts = objects.indices.filter { index in
            guard let object = objects[index] as? Profile else { return false }
            return object["NSName"] != nil && object["NSSize"] is NSNumber
        }
        guard fonts.count == 1, var font = objects[fonts[0]] as? Profile else {
            throw FontError("Unrecognized font archive in Terminal profile \(name).")
        }
        if (font["NSSize"] as? NSNumber)?.doubleValue == Double(pointSize) { continue }
        font["NSSize"] = Double(pointSize)
        objects[fonts[0]] = font
        archive["$objects"] = objects
        result[name]?["Font"] = try PropertyListSerialization.data(fromPropertyList: archive, format: .binary, options: 0)
    }
    return result
}

/// Resize both iTerm2 font descriptors, including faces inherited from its bundled defaults.
func itermProfiles(_ profiles: [Profile], defaults: Profile) throws -> [Profile] {
    try profiles.map { profile in
        var result = profile
        for key in ["Normal Font", "Non Ascii Font"] {
            guard let font = (profile[key] ?? defaults[key]) as? String,
                  let split = font.lastIndex(of: " "), split > font.startIndex,
                  let size = Double(font[font.index(after: split)...]) else {
                throw FontError("Cannot read \(key) in iTerm2 profile \(profile["Name"] ?? "(unnamed)").")
            }
            if size != Double(pointSize) || profile[key] == nil {
                result[key] = "\(font[..<split]) \(Int(pointSize))"
            }
        }
        return result
    }
}

/// Read a persisted user preference in its own domain.
func preference(_ domain: CFString, _ key: String) -> AnyObject? {
    CFPreferencesCopyValue(key as CFString, domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
}

/// Validate the complete set of edits before applying any preference changes.
func apply(checkOnly: Bool) throws -> Bool {
    let terminal = "com.apple.Terminal" as CFString
    let iterm = "com.googlecode.iterm2" as CFString
    let accessibility = "com.apple.universalaccess" as CFString
    var changes: [(domain: CFString, key: String, before: AnyObject?, after: NSObject)] = []

    func plan(_ domain: CFString, _ key: String, _ update: (AnyObject?) throws -> NSObject) rethrows {
        let before = preference(domain, key)
        let after = try update(before)
        if !after.isEqual(before) { changes.append((domain, key, before, after)) }
    }

    try plan(accessibility, "FontSizeCategory") { old in
        guard old == nil || old is Profile else { throw FontError("Unexpected macOS reading-size preferences.") }
        var values = old as? Profile ?? ["version": "3.0"]
        values["global"] = readingCategory
        return values as NSDictionary
    }
    plan(kCFPreferencesAnyApplication, "UIPreferredContentSizeCategoryName") { _ in contentCategory as NSString }

    var terminalCount = 0, itermCount = 0
    if preference(terminal, "Window Settings") != nil {
        try plan(terminal, "Window Settings") { old in
            guard let profiles = old as? [String: Profile] else { throw FontError("Cannot read Terminal profiles.") }
            terminalCount = profiles.count
            return try terminalProfiles(profiles) as NSDictionary
        }
    }

    if preference(iterm, "LoadPrefsFromCustomFolder") as? Bool == true {
        throw FontError("iTerm2 loads preferences from a custom location. Its local preferences are not authoritative.")
    }
    if preference(iterm, "New Bookmarks") != nil {
        try plan(iterm, "New Bookmarks") { old in
            guard let profiles = old as? [Profile] else { throw FontError("Cannot read iTerm2 profiles.") }
            itermCount = profiles.count
            let bundle = NSWorkspace.shared.urlForApplication(withBundleIdentifier: iterm as String).flatMap { Bundle(url: $0) }
            let defaults = bundle?.url(forResource: "DefaultBookmark", withExtension: "plist")
                .flatMap { NSDictionary(contentsOf: $0) as? Profile } ?? [:]
            return try itermProfiles(profiles, defaults: defaults) as NSArray
        }
    }

    for change in changes {
        if checkOnly {
            print("Needs update: \(change.domain) / \(change.key)")
            continue
        }
        // Avoid overwriting a profile edit made since the command read its settings.
        guard CFPreferencesSynchronize(change.domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) else {
            throw FontError("Could not read \(change.domain) before saving.")
        }
        let current = preference(change.domain, change.key) as? NSObject
        guard current?.isEqual(change.before) ?? (change.before == nil) else {
            throw FontError("Preferences changed during the update. Run the command again.")
        }
        CFPreferencesSetValue(change.key as CFString, change.after, change.domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        guard CFPreferencesSynchronize(change.domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost),
              change.after.isEqual(preference(change.domain, change.key)) else {
            throw FontError("Could not save \(change.domain) / \(change.key).")
        }
    }
    let matches = !checkOnly || changes.isEmpty
    print("\(matches ? "Verified" : "Target") \(Int(pointSize)) pt (Terminal profiles: \(terminalCount), iTerm2 profiles: \(itermCount)).")
    return matches
}

#if !FONT_SIZE_FIXTURE
let args = Array(CommandLine.arguments.dropFirst())
if args == ["--help"] {
    print("Usage: font-size.swift [--check]\nApply the 14 pt reading and terminal defaults. --check reports differences without writing.")
} else if args.isEmpty || args == ["--check"] {
    do { exit(try apply(checkOnly: !args.isEmpty) ? 0 : 1) }
    catch { fputs("font-size: \(error.localizedDescription)\n", stderr); exit(1) }
} else {
    fputs("Usage: font-size.swift [--check]\n", stderr)
    exit(2)
}
#endif
