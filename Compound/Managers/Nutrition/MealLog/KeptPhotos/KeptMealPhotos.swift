//
//  KeptMealPhotos.swift
//  Compound
//
//  Photos of meals taken with no signal, kept on this phone until an AI can read them. One for each meal.
//

import UIKit

struct KeptMealPhoto: Identifiable, Equatable {
    /// The meal it was taken for, which it is logged as.
    let mealId: String
    /// When it was eaten.
    let date: Date
    let url: URL

    var id: String { mealId }
    var image: UIImage? { UIImage(contentsOfFile: url.path) }
    /// What was said about it. Silent: without a file nothing was.
    var note: String { (try? String(contentsOf: noteURL, encoding: .utf8)) ?? "" }
    /// Beside it, under the same name.
    fileprivate var noteURL: URL { url.deletingPathExtension().appendingPathExtension("txt") }
}

struct KeptMealPhotos {
    private let folder: URL

    /// - Parameter root: where every account's folder is.
    init(userId: String, root: URL = .applicationSupportDirectory) {
        folder = root.appending(path: "KeptMealPhotos", directoryHint: .isDirectory)
            .appending(path: userId, directoryHint: .isDirectory)
    }

    /// The latest meal first.
    var all: [KeptMealPhoto] {
        // Silent: with no folder yet there are none.
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap(Self.photo).sorted { $0.date > $1.date }
    }

    /// Takes the place of the one kept for the same meal.
    func keep(_ image: UIImage, note: String = "", mealId: String, date: Date) throws {
        guard let data = image.jpegData(compressionQuality: 0.8) else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "\(Int(date.timeIntervalSince1970))_\(mealId).jpg")
        let options: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        try data.write(to: url, options: options)
        try Data(note.utf8).write(to: KeptMealPhoto(mealId: mealId, date: date, url: url).noteURL, options: options)
        for old in all where old.mealId == mealId && old.url.lastPathComponent != url.lastPathComponent {
            try FileManager.default.removeItem(at: old.url)
            try? FileManager.default.removeItem(at: old.noteURL)
        }
    }

    func remove(mealId: String) {
        // Silent: one that is gone already is what was asked for.
        for photo in all where photo.mealId == mealId {
            try? FileManager.default.removeItem(at: photo.url)
            try? FileManager.default.removeItem(at: photo.noteURL)
        }
    }

    /// For an account that is deleted.
    func removeAll() {
        try? FileManager.default.removeItem(at: folder)
    }

    /// "1767110400_<meal id>.jpg"
    private static func photo(at url: URL) -> KeptMealPhoto? {
        let parts = url.deletingPathExtension().lastPathComponent.split(separator: "_", maxSplits: 1)
        guard url.pathExtension == "jpg", parts.count == 2, let seconds = TimeInterval(parts[0]) else { return nil }
        return KeptMealPhoto(mealId: String(parts[1]), date: Date(timeIntervalSince1970: seconds), url: url)
    }
}
