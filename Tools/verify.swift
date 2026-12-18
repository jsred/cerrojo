import CryptoKit
import Foundation

// Run from the repository root with the ZIP and its detached signature.
guard CommandLine.arguments.count == 3 else {
  print("Usage: swift Tools/verify.swift archive.zip archive.zip.sig")
  exit(2)
}
let info = try Data(contentsOf: URL(fileURLWithPath: "Info.plist"))
struct ReleaseInfo: Decodable { let SUPublicEDKey: String }
let key = try PropertyListDecoder().decode(ReleaseInfo.self, from: info)
guard let raw = Data(base64Encoded: key.SUPublicEDKey) else {
  print("Invalid release key")
  exit(1)
}
let verifier = try Curve25519.Signing.PublicKey(rawRepresentation: raw)
let archive = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
let encoded = try String(contentsOfFile: CommandLine.arguments[2], encoding: .utf8)
guard let signature = Data(base64Encoded: encoded.trimmingCharacters(in: .whitespacesAndNewlines)),
  verifier.isValidSignature(signature, for: archive)
else {
  print("Invalid signature")
  exit(1)
}
print("Verified Cerrojo release signature")
