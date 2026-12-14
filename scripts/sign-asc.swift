// Sign one JWT input locally. CryptoKit returns the 64-byte ES256 signature JWTs require.
import CryptoKit
import Foundation

do {
    let input = FileHandle.standardInput.readDataToEndOfFile().split(separator: 10, maxSplits: 1)
    guard input.count == 2 else { exit(1) }
    let pem = String(decoding: input[1], as: UTF8.self)
    let key = try P256.Signing.PrivateKey(pemRepresentation: pem)
    let signature = try key.signature(for: Data(input[0]))
    FileHandle.standardOutput.write(signature.rawRepresentation)
} catch {
    exit(1)
}
