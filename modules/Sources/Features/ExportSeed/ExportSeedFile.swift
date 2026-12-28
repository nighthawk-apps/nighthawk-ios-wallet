//
//  ExportSeedFile.swift
//  ExportSeed
//

import Foundation

public enum ExportSeedFile {
    static let prefix = "encrypted_seed_"

    /// The export screen deletes its PDF after two minutes. An app that is closed before that leaves
    /// the file behind; call this at launch.
    public static func deleteLeftovers(in directory: URL = FileManager.default.temporaryDirectory) {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.lastPathComponent.hasPrefix(prefix) {
            try? FileManager.default.removeItem(at: file)
        }
    }
}
