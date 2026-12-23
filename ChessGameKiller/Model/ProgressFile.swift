import Foundation

/// The small JSON files that hold what the player has built up: the army, training, puzzles,
/// the thinking drills, endgames, the opening repertoire, saved games and friend games. Each
/// store keeps one file in Application Support and reads it through here.
///
/// Nothing a build can't read is ever written over:
/// - A file that can't be read at all (its format changed in an update, or it was damaged) is
///   moved aside as `<name>.unreadable-<date>.json`, and the store starts fresh.
/// - A file that reads except for some of its items (one saved game of many, say: `Lossy`)
///   keeps the items that read, and a copy of the whole file is put aside the same way before
///   any save can drop the rest.
/// Files put aside are kept, one per date, so a later build can read them back.
enum ProgressFile {
    /// Where a store's file lives.
    static func url(_ name: String) -> URL? {
        try? FileManager.default
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent(name)
    }

    /// The value saved at `url`, or nil when there is no file there. A file that won't decode is
    /// set aside, and nil comes back for it too. When items inside it were skipped (`Lossy`),
    /// what did read comes back and a copy of the file is kept aside.
    static func read<Saved: Decodable>(
        _ type: Saved.Type, at url: URL?, decoder: JSONDecoder = JSONDecoder(), now: Date = .now
    ) -> Saved? {
        guard let url else { return nil }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            // No file is the usual case: nothing was saved yet. A file that is there but won't
            // open is moved out of the way, so the store's next save can't replace it.
            if FileManager.default.fileExists(atPath: url.path) {
                NSLog("Couldn't open %@, so it was set aside: %@", url.lastPathComponent, "\(error)")
                setAside(url, now: now)
            }
            return nil
        }
        let skipped = SkippedItems()
        decoder.userInfo[.skippedItems] = skipped
        defer { decoder.userInfo[.skippedItems] = nil }
        do {
            let saved = try decoder.decode(type, from: data)
            if skipped.count > 0 {
                NSLog("%ld item(s) in %@ couldn't be read, so a copy of the file was kept", skipped.count, url.lastPathComponent)
                keepCopy(of: url, now: now)
            }
            return saved
        } catch {
            NSLog("Couldn't read %@, so it was set aside: %@", url.lastPathComponent, "\(error)")
            setAside(url, now: now)
            return nil
        }
    }

    // MARK: Before the phone is unlocked

    /// Whether iOS started the app before the first unlock after a restart, which it does when a
    /// Live Activity was up. Nothing the player has saved can be read then, so nothing may run.
    /// The app leaves on a yes, so a yes has to be certain: only the lock refuses a protected
    /// file and still lets an unprotected one be made beside it.
    static func phoneNeverUnlocked(in folder: URL? = url("unlock-check")?.deletingLastPathComponent()) -> Bool {
        guard let folder else { return false }
        let check = folder.appendingPathComponent("unlock-check")
        if (try? Data(contentsOf: check)) != nil { return false }
        do {
            // Not made yet, or it won't open: made anew.
            try Data([1]).write(to: check, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return false
        } catch {
            guard isRefused(error) else { return false }
        }
        return (try? Data([1]).write(to: folder.appendingPathComponent("unlock-check-open"), options: .noFileProtection)) != nil
    }

    /// The system said no to opening or making a file, for want of permission.
    private static func isRefused(_ error: Error) -> Bool {
        let error = error as NSError
        if error.domain == NSCocoaErrorDomain,
           error.code == CocoaError.fileReadNoPermission.rawValue || error.code == CocoaError.fileWriteNoPermission.rawValue {
            return true
        }
        guard let cause = error.userInfo[NSUnderlyingErrorKey] as? NSError, cause.domain == NSPOSIXErrorDomain else { return false }
        return cause.code == Int(EPERM) || cause.code == Int(EACCES)
    }

    // MARK: Files put aside

    /// Every file put aside for `url`, oldest first: `<name>.unreadable-<date>.json`, and
    /// `<name>.unreadable.json` from builds that kept only one.
    static func asides(for url: URL) -> [URL] {
        let folder = url.deletingLastPathComponent()
        let prefix = url.deletingPathExtension().lastPathComponent + ".unreadable"
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names
            .filter { $0.hasPrefix(prefix + ".") || $0.hasPrefix(prefix + "-") }
            .sorted()
            .map { folder.appendingPathComponent($0) }
    }

    /// Moves the file out of the way, next to the original, under a name of its own. Files set
    /// aside before it stay. Returns where it went, or nil when it couldn't be moved.
    @discardableResult
    static func setAside(_ url: URL, now: Date = .now) -> URL? {
        let aside = freeAsideURL(for: url, now: now)
        do {
            try FileManager.default.moveItem(at: url, to: aside)
            return aside
        } catch {
            NSLog("Couldn't set %@ aside: %@", url.lastPathComponent, "\(error)")
            return nil
        }
    }

    /// Copies the file aside and leaves the original where it is, for a file that read only in
    /// part. The same bytes are never kept twice, so a file nothing has saved over since the
    /// last launch isn't copied again.
    @discardableResult
    static func keepCopy(of url: URL, now: Date = .now) -> URL? {
        let files = FileManager.default
        if let same = asides(for: url).first(where: { files.contentsEqual(atPath: $0.path, andPath: url.path) }) {
            return same
        }
        let aside = freeAsideURL(for: url, now: now)
        do {
            try files.copyItem(at: url, to: aside)
            return aside
        } catch {
            NSLog("Couldn't keep a copy of %@: %@", url.lastPathComponent, "\(error)")
            return nil
        }
    }

    /// `games.unreadable-20261218-204300.json` for `games.json`: the date and time in UTC. A
    /// second file in the same second gets `-2`, `-3` and so on.
    private static func freeAsideURL(for url: URL, now: Date) -> URL {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let folder = url.deletingLastPathComponent()
        let stem = url.deletingPathExtension().lastPathComponent + ".unreadable-" + formatter.string(from: now)
        let ending = url.pathExtension.isEmpty ? "" : "." + url.pathExtension
        var candidate = folder.appendingPathComponent(stem + ending)
        var number = 2
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = folder.appendingPathComponent("\(stem)-\(number)\(ending)")
            number += 1
        }
        return candidate
    }
}

/// Counts the items `Lossy` skipped while one file was being read, so `ProgressFile.read`
/// knows the file holds more than came back.
final class SkippedItems: @unchecked Sendable {
    var count = 0
}

extension CodingUserInfoKey {
    /// Where `ProgressFile.read` hands `Lossy` its count of skipped items.
    static let skippedItems = CodingUserInfoKey(rawValue: "ProgressFile.skippedItems")!
}

/// Decodes a value when it can, and stands in for it with nil when it can't, so one
/// unreadable item never costs the rest. Read through `ProgressFile.read`, a skipped item is
/// counted, and the file it came from is kept aside before a save can drop the item for good.
struct Lossy<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: Decoder) throws {
        let read = try? Value(from: decoder)
        if read == nil {
            (decoder.userInfo[.skippedItems] as? SkippedItems)?.count += 1
        }
        value = read
    }
}

extension KeyedDecodingContainer {
    /// A value a saved file may or may not have: nil when the key is missing, and nil when what
    /// is there can't be read as `type`, so an extra detail never costs the record it sits in.
    func lenient<Value: Decodable>(_ type: Value.Type, forKey key: Key) -> Value? {
        (try? decodeIfPresent(type, forKey: key)) ?? nil
    }
}
