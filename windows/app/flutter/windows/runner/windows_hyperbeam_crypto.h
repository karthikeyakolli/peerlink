#ifndef RUNNER_WINDOWS_HYPERBEAM_CRYPTO_H_
#define RUNNER_WINDOWS_HYPERBEAM_CRYPTO_H_

#include <cstdint>
#include <vector>

// Native Windows CNG (BCrypt) AES-256-GCM + HKDF-SHA256 primitives matching
// Android HyperBeamCrypto.java for future negotiated PLHB/1 session encryption.
namespace hyperbeam_crypto {

constexpr size_t kKeyBytes = 32;
constexpr size_t kNonceBytes = 12;
constexpr size_t kTagBytes = 16;

// Derives a 32-byte session key using HKDF-SHA256 (RFC 5869).
bool DeriveKeyHkdfSha256(const std::vector<uint8_t>& ikm,
                         const std::vector<uint8_t>& salt,
                         const std::vector<uint8_t>& info,
                         std::vector<uint8_t>* out_key);

// Encrypts plaintext using AES-256-GCM; outputs ciphertext followed by 16-byte tag.
bool Aes256GcmEncrypt(const std::vector<uint8_t>& key,
                      const std::vector<uint8_t>& nonce,
                      const std::vector<uint8_t>& aad,
                      const std::vector<uint8_t>& plaintext,
                      std::vector<uint8_t>* out_ciphertext_and_tag);

// Decrypts ciphertext+16-byte tag using AES-256-GCM; returns false on auth failure.
bool Aes256GcmDecrypt(const std::vector<uint8_t>& key,
                      const std::vector<uint8_t>& nonce,
                      const std::vector<uint8_t>& aad,
                      const std::vector<uint8_t>& ciphertext_and_tag,
                      std::vector<uint8_t>* out_plaintext);

// Verifies HKDF-SHA256 + AES-256-GCM round-trip and tamper rejection.
bool SelfTest();

}  // namespace hyperbeam_crypto

#endif  // RUNNER_WINDOWS_HYPERBEAM_CRYPTO_H_
