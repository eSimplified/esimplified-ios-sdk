//
//  DefaultStorageProvider.swift
//  EsimplifiedSDK
//
//  Created by Kieran on 2026/06/04.
//

import Foundation
import Security

protocol KeychainOperations {
    func add(_ attributes: [String: Any]) -> OSStatus
    func update(_ query: [String: Any], with attributes: [String: Any]) -> OSStatus
    func copyMatching(_ query: [String: Any]) -> (status: OSStatus, data: Data?)
    func delete(_ query: [String: Any]) -> OSStatus
}

struct SystemKeychain: KeychainOperations {

    func add(_ attributes: [String: Any]) -> OSStatus {
        SecItemAdd(attributes as CFDictionary, nil)
    }

    func update(_ query: [String: Any], with attributes: [String: Any]) -> OSStatus {
        SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
    }

    func copyMatching(_ query: [String: Any]) -> (status: OSStatus, data: Data?) {
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        return (status, result as? Data)
    }

    func delete(_ query: [String: Any]) -> OSStatus {
        SecItemDelete(query as CFDictionary)
    }
}

protocol ThrowingStorageReader {
    func read(forKey key: String) throws -> String?
}

final class DefaultStorageProvider: StorageProvider, ThrowingStorageReader {

    private let service: String
    private let keychain: KeychainOperations

    init(service: String = "io.esimplified.sdk", keychain: KeychainOperations = SystemKeychain()) {
        self.service = service
        self.keychain = keychain
    }

    func save(_ value: String, forKey key: String) throws {
        guard let data = value.data(using: .utf8) else { return }
        let newValue: [String: Any] = [kSecValueData as String: data]
        let updated = keychain.update(item(key), with: newValue)
        if updated == errSecSuccess { return }
        guard updated == errSecItemNotFound else { throw Self.failure(updated) }

        var newItem = item(key)
        newItem[kSecValueData as String] = data
        newItem[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        var added = keychain.add(newItem)
        if added == errSecDuplicateItem {
            added = keychain.update(item(key), with: newValue)
        }
        guard added == errSecSuccess else { throw Self.failure(added) }
    }

    func retrieve(forKey key: String) -> String? {
        (try? read(forKey: key)) ?? nil
    }

    func read(forKey key: String) throws -> String? {
        var query = item(key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        let (status, data) = keychain.copyMatching(query)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw Self.failure(status) }
        return data.flatMap { String(data: $0, encoding: .utf8) }
    }

    func delete(forKey key: String) throws {
        let status = keychain.delete(item(key))
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Self.failure(status) }
    }

    func clear() throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service
        ]
        let status = keychain.delete(query)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw Self.failure(status) }
    }

    private func item(_ key: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
    }

    private static func failure(_ status: OSStatus) -> SdkError {
        .unknown(NSError(domain: "Keychain", code: Int(status)))
    }
}
