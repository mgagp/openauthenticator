import Foundation
import Security
#if os(iOS)
import Flutter
#else
import FlutterMacOS
#endif

/// Non-exportable EC P-256 signing keys in the Secure Enclave (EzKey device keys), on iOS and macOS.
///
/// The tier is read back from the key ([keyTier]), never assumed from the request (#108): `standard`
/// when the key's token is the Secure Enclave, `none` otherwise (the iOS simulator, a Mac without a
/// Secure Enclave). There is no `strong` tier on Apple platforms. The private key never leaves the
/// key store: the channel only carries aliases, the string to sign, signatures, public keys and
/// tiers. Error messages never contain the signed payload.
public class EzkeyKeystorePlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    #if os(iOS)
    let messenger = registrar.messenger()
    #else
    let messenger = registrar.messenger
    #endif
    let channel = FlutterMethodChannel(name: "org.ezkey.keystore", binaryMessenger: messenger)
    registrar.addMethodCallDelegate(EzkeyKeystorePlugin(), channel: channel)
  }

  private let queue = DispatchQueue(label: "org.ezkey.keystore")

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    queue.async {
      do {
        let args = call.arguments as? [String: Any] ?? [:]
        let value: Any?
        switch call.method {
        case "generateKeyPair": value = try Self.generateKeyPair(try Self.require(args, "alias"))
        case "sign": value = try Self.sign(try Self.require(args, "alias"), try Self.require(args, "payload"))
        case "publicKey": value = try Self.publicKey(try Self.require(args, "alias"))
        case "keyTier": value = try Self.keyTier(try Self.require(args, "alias"))
        case "deleteKeyPair":
          try Self.delete(try Self.require(args, "alias"))
          value = nil
        case "aliases": value = try Self.aliases(prefix: args["prefix"] as? String ?? "")
        default:
          DispatchQueue.main.async { result(FlutterMethodNotImplemented) }
          return
        }
        DispatchQueue.main.async { result(value) }
      } catch let error as KeystoreFailure {
        DispatchQueue.main.async { result(FlutterError(code: error.code, message: error.message, details: nil)) }
      } catch {
        DispatchQueue.main.async { result(FlutterError(code: "keystore_error", message: "Unknown", details: nil)) }
      }
    }
  }

  // MARK: - Key operations

  private static func generateKeyPair(_ alias: String) throws -> [String: String] {
    // Replace any key left under the alias, as the Android Keystore does.
    try delete(alias)
    var privateAttributes: [String: Any] = [
      kSecAttrIsPermanent as String: true,
      kSecAttrApplicationTag as String: tag(alias),
    ]
    var error: Unmanaged<CFError>?
    // Usable whenever the device was unlocked once since boot (no user presence: the app confirms
    // the action itself), never leaving this device.
    guard let access = SecAccessControlCreateWithFlags(
      nil, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, secureEnclaveAvailable ? .privateKeyUsage : [], &error
    ) else { throw KeystoreFailure.error("AccessControl") }
    privateAttributes[kSecAttrAccessControl as String] = access

    var attributes: [String: Any] = [
      kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
      kSecAttrKeySizeInBits as String: 256,
      kSecPrivateKeyAttrs as String: privateAttributes,
    ]
    if secureEnclaveAvailable {
      attributes[kSecAttrTokenID as String] = kSecAttrTokenIDSecureEnclave
    }
    #if os(macOS)
    attributes[kSecUseDataProtectionKeychain as String] = true
    #endif
    guard let key = SecKeyCreateRandomKey(attributes as CFDictionary, &error), let publicKey = SecKeyCopyPublicKey(key) else {
      throw KeystoreFailure.error("KeyGeneration")
    }
    // What was requested proves nothing: the tier is what the key store says about the key it made.
    return ["publicKey": try spki(of: publicKey), "tier": tier(of: key)]
  }

  private static func sign(_ alias: String, _ payload: String) throws -> String {
    guard let key = try findKey(alias) else { throw KeystoreFailure.notFound(alias) }
    var error: Unmanaged<CFError>?
    guard let signature = SecKeyCreateSignature(
      key, .ecdsaSignatureMessageX962SHA256, Data(payload.utf8) as CFData, &error
    ) else { throw KeystoreFailure.error("Signature") }
    return (signature as Data).base64EncodedString()
  }

  private static func publicKey(_ alias: String) throws -> String? {
    guard let key = try findKey(alias), let publicKey = SecKeyCopyPublicKey(key) else { return nil }
    return try spki(of: publicKey)
  }

  private static func keyTier(_ alias: String) throws -> String? {
    guard let key = try findKey(alias) else { return nil }
    return tier(of: key)
  }

  private static func delete(_ alias: String) throws {
    let status = SecItemDelete(query(tag: tag(alias)) as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else { throw KeystoreFailure.error("Delete") }
  }

  private static func aliases(prefix: String) throws -> [String] {
    var query = query(tag: nil)
    query[kSecReturnAttributes as String] = true
    query[kSecMatchLimit as String] = kSecMatchLimitAll
    var found: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &found)
    if status == errSecItemNotFound { return [] }
    guard status == errSecSuccess, let items = found as? [[String: Any]] else { throw KeystoreFailure.error("Query") }
    return items
      .compactMap { ($0[kSecAttrApplicationTag as String] as? Data).flatMap { String(data: $0, encoding: .utf8) } }
      .filter { $0.hasPrefix(prefix) }
  }

  // MARK: - Helpers

  /// True when this device has a Secure Enclave (not the iOS simulator, nor a Mac without one).
  private static let secureEnclaveAvailable: Bool = {
    #if targetEnvironment(simulator)
    return false
    #else
    var error: Unmanaged<CFError>?
    guard let access = SecAccessControlCreateWithFlags(
      nil, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, .privateKeyUsage, &error
    ) else { return false }
    let attributes: [String: Any] = [
      kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
      kSecAttrKeySizeInBits as String: 256,
      kSecAttrTokenID as String: kSecAttrTokenIDSecureEnclave,
      kSecPrivateKeyAttrs as String: [kSecAttrIsPermanent as String: false, kSecAttrAccessControl as String: access],
    ]
    return SecKeyCreateRandomKey(attributes as CFDictionary, &error) != nil
    #endif
  }()

  private static func tag(_ alias: String) -> Data { Data(alias.utf8) }

  private static func query(tag: Data?) -> [String: Any] {
    var query: [String: Any] = [
      kSecClass as String: kSecClassKey,
      kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
      kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
    ]
    if let tag = tag { query[kSecAttrApplicationTag as String] = tag }
    #if os(macOS)
    query[kSecUseDataProtectionKeychain as String] = true
    #endif
    return query
  }

  private static func findKey(_ alias: String) throws -> SecKey? {
    var query = query(tag: tag(alias))
    query[kSecReturnRef as String] = true
    var found: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &found)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess, let key = found else { throw KeystoreFailure.error("Query") }
    return (key as! SecKey)
  }

  private static func tier(of key: SecKey) -> String {
    let attributes = SecKeyCopyAttributes(key) as? [String: Any]
    let token = attributes?[kSecAttrTokenID as String] as? String
    return token == (kSecAttrTokenIDSecureEnclave as String) ? "standard" : "none"
  }

  /// SubjectPublicKeyInfo DER of a P-256 key: the fixed header, then the uncompressed point.
  private static let spkiHeader = Data([
    0x30, 0x59, 0x30, 0x13, 0x06, 0x07, 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x02, 0x01,
    0x06, 0x08, 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x03, 0x01, 0x07, 0x03, 0x42, 0x00,
  ])

  private static func spki(of publicKey: SecKey) throws -> String {
    var error: Unmanaged<CFError>?
    guard let point = SecKeyCopyExternalRepresentation(publicKey, &error) as Data?, point.count == 65 else {
      throw KeystoreFailure.error("PublicKey")
    }
    return (spkiHeader + point).base64EncodedString()
  }

  private static func require(_ args: [String: Any], _ name: String) throws -> String {
    guard let value = args[name] as? String else { throw KeystoreFailure.invalid("Missing argument: \(name)") }
    return value
  }
}

private struct KeystoreFailure: Error {
  let code: String
  let message: String

  static func notFound(_ alias: String) -> KeystoreFailure { KeystoreFailure(code: "key_not_found", message: "No key for alias \(alias)") }
  static func invalid(_ message: String) -> KeystoreFailure { KeystoreFailure(code: "invalid_arguments", message: message) }
  static func error(_ type: String) -> KeystoreFailure { KeystoreFailure(code: "keystore_error", message: type) }
}
