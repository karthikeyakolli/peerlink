#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#include <bcrypt.h>

#include "windows_hyperbeam_crypto.h"

#include <cstring>
#include <limits>

namespace hyperbeam_crypto {
namespace {

bool FitsUlong(size_t n) {
  return n <= static_cast<size_t>((std::numeric_limits<ULONG>::max)());
}

bool HmacSha256(const std::vector<uint8_t>& key,
                const std::vector<uint8_t>& data,
                std::vector<uint8_t>* out_mac) {
  if (!out_mac || !FitsUlong(key.size()) || !FitsUlong(data.size())) {
    return false;
  }
  BCRYPT_ALG_HANDLE alg = nullptr;
  BCRYPT_HASH_HANDLE hash = nullptr;
  bool ok = false;
  if (BCryptOpenAlgorithmProvider(&alg, BCRYPT_SHA256_ALGORITHM, nullptr,
                                  BCRYPT_ALG_HANDLE_HMAC_FLAG) != 0) {
    return false;
  }
  if (BCryptCreateHash(
          alg, &hash, nullptr, 0,
          key.empty() ? nullptr : const_cast<PUCHAR>(key.data()),
          static_cast<ULONG>(key.size()), 0) == 0) {
    NTSTATUS hash_status = 0;
    if (!data.empty()) {
      hash_status = BCryptHashData(hash, const_cast<PUCHAR>(data.data()),
                                   static_cast<ULONG>(data.size()), 0);
    }
    if (hash_status == 0) {
      out_mac->resize(32);
      ok = (BCryptFinishHash(hash, out_mac->data(), 32, 0) == 0);
    }
    BCryptDestroyHash(hash);
  }
  BCryptCloseAlgorithmProvider(alg, 0);
  return ok;
}

}  // namespace

bool DeriveKeyHkdfSha256(const std::vector<uint8_t>& ikm,
                         const std::vector<uint8_t>& salt,
                         const std::vector<uint8_t>& info,
                         std::vector<uint8_t>* out_key) {
  if (!out_key || ikm.empty()) return false;
  std::vector<uint8_t> effective_salt =
      salt.empty() ? std::vector<uint8_t>(32, 0) : salt;
  std::vector<uint8_t> prk;
  if (!HmacSha256(effective_salt, ikm, &prk)) return false;

  std::vector<uint8_t> expand_input = info;
  expand_input.push_back(0x01);
  return HmacSha256(prk, expand_input, out_key) && out_key->size() == kKeyBytes;
}

bool Aes256GcmEncrypt(const std::vector<uint8_t>& key,
                      const std::vector<uint8_t>& nonce,
                      const std::vector<uint8_t>& aad,
                      const std::vector<uint8_t>& plaintext,
                      std::vector<uint8_t>* out_ciphertext_and_tag) {
  if (!out_ciphertext_and_tag || key.size() != kKeyBytes ||
      nonce.size() != kNonceBytes || !FitsUlong(aad.size()) ||
      !FitsUlong(plaintext.size())) {
    return false;
  }

  BCRYPT_ALG_HANDLE alg = nullptr;
  BCRYPT_KEY_HANDLE key_handle = nullptr;
  bool ok = false;

  if (BCryptOpenAlgorithmProvider(&alg, BCRYPT_AES_ALGORITHM, nullptr, 0) != 0) {
    return false;
  }
  if (BCryptSetProperty(
          alg, BCRYPT_CHAINING_MODE,
          reinterpret_cast<PUCHAR>(const_cast<wchar_t*>(BCRYPT_CHAIN_MODE_GCM)),
          sizeof(BCRYPT_CHAIN_MODE_GCM), 0) == 0 &&
      BCryptGenerateSymmetricKey(alg, &key_handle, nullptr, 0,
                                 const_cast<PUCHAR>(key.data()),
                                 static_cast<ULONG>(key.size()), 0) == 0) {
    std::vector<uint8_t> tag(kTagBytes, 0);
    std::vector<uint8_t> ciphertext(plaintext.size());

    BCRYPT_AUTHENTICATED_CIPHER_MODE_INFO auth_info;
    BCRYPT_INIT_AUTH_MODE_INFO(auth_info);
    auth_info.pbNonce = const_cast<PUCHAR>(nonce.data());
    auth_info.cbNonce = static_cast<ULONG>(nonce.size());
    auth_info.pbAuthData = aad.empty() ? nullptr : const_cast<PUCHAR>(aad.data());
    auth_info.cbAuthData = static_cast<ULONG>(aad.size());
    auth_info.pbTag = tag.data();
    auth_info.cbTag = static_cast<ULONG>(tag.size());

    ULONG out_len = 0;
    if (BCryptEncrypt(
            key_handle,
            plaintext.empty() ? nullptr : const_cast<PUCHAR>(plaintext.data()),
            static_cast<ULONG>(plaintext.size()), &auth_info, nullptr, 0,
            ciphertext.empty() ? nullptr : ciphertext.data(),
            static_cast<ULONG>(ciphertext.size()), &out_len, 0) == 0 &&
        out_len == plaintext.size()) {
      ciphertext.resize(out_len);
      out_ciphertext_and_tag->clear();
      out_ciphertext_and_tag->reserve(ciphertext.size() + tag.size());
      out_ciphertext_and_tag->insert(out_ciphertext_and_tag->end(),
                                     ciphertext.begin(), ciphertext.end());
      out_ciphertext_and_tag->insert(out_ciphertext_and_tag->end(), tag.begin(),
                                     tag.end());
      ok = true;
    }
    BCryptDestroyKey(key_handle);
  }
  BCryptCloseAlgorithmProvider(alg, 0);
  return ok;
}

bool Aes256GcmDecrypt(const std::vector<uint8_t>& key,
                      const std::vector<uint8_t>& nonce,
                      const std::vector<uint8_t>& aad,
                      const std::vector<uint8_t>& ciphertext_and_tag,
                      std::vector<uint8_t>* out_plaintext) {
  if (!out_plaintext || key.size() != kKeyBytes ||
      nonce.size() != kNonceBytes || ciphertext_and_tag.size() < kTagBytes ||
      !FitsUlong(aad.size())) {
    return false;
  }

  const size_t ct_len = ciphertext_and_tag.size() - kTagBytes;
  if (!FitsUlong(ct_len)) {
    return false;
  }
  const uint8_t* ct_ptr = ciphertext_and_tag.data();
  const uint8_t* tag_ptr = ct_ptr + ct_len;

  BCRYPT_ALG_HANDLE alg = nullptr;
  BCRYPT_KEY_HANDLE key_handle = nullptr;
  bool ok = false;

  if (BCryptOpenAlgorithmProvider(&alg, BCRYPT_AES_ALGORITHM, nullptr, 0) != 0) {
    return false;
  }
  if (BCryptSetProperty(
          alg, BCRYPT_CHAINING_MODE,
          reinterpret_cast<PUCHAR>(const_cast<wchar_t*>(BCRYPT_CHAIN_MODE_GCM)),
          sizeof(BCRYPT_CHAIN_MODE_GCM), 0) == 0 &&
      BCryptGenerateSymmetricKey(alg, &key_handle, nullptr, 0,
                                 const_cast<PUCHAR>(key.data()),
                                 static_cast<ULONG>(key.size()), 0) == 0) {
    std::vector<uint8_t> plaintext(ct_len);
    BCRYPT_AUTHENTICATED_CIPHER_MODE_INFO auth_info;
    BCRYPT_INIT_AUTH_MODE_INFO(auth_info);
    auth_info.pbNonce = const_cast<PUCHAR>(nonce.data());
    auth_info.cbNonce = static_cast<ULONG>(nonce.size());
    auth_info.pbAuthData = aad.empty() ? nullptr : const_cast<PUCHAR>(aad.data());
    auth_info.cbAuthData = static_cast<ULONG>(aad.size());
    auth_info.pbTag = const_cast<PUCHAR>(tag_ptr);
    auth_info.cbTag = static_cast<ULONG>(kTagBytes);

    ULONG out_len = 0;
    if (BCryptDecrypt(key_handle,
                      ct_len == 0 ? nullptr : const_cast<PUCHAR>(ct_ptr),
                      static_cast<ULONG>(ct_len), &auth_info, nullptr, 0,
                      plaintext.empty() ? nullptr : plaintext.data(),
                      static_cast<ULONG>(plaintext.size()), &out_len, 0) == 0 &&
        out_len == ct_len) {
      plaintext.resize(out_len);
      *out_plaintext = std::move(plaintext);
      ok = true;
    }
    BCryptDestroyKey(key_handle);
  }
  BCryptCloseAlgorithmProvider(alg, 0);
  return ok;
}

bool SelfTest() {
  static const uint8_t kIkm[] = {'P', 'L', 'H', 'B', '/', '1', '-', 's',
                                 'e', 'l', 'f', '-', 't', 'e', 's', 't',
                                 '-', 'i', 'k', 'm'};
  static const uint8_t kSalt[] = {0x01, 0x02, 0x03, 0x04, 0x05, 0x06,
                                  0x07, 0x08, 0x09, 0x0A, 0x0B, 0x0C,
                                  0x0D, 0x0E, 0x0F, 0x10};
  static const uint8_t kInfo[] = {'p', 'e', 'e', 'r', 'l', 'i', 'n', 'k',
                                  '-', 'h', 'b', '-', 'v', '1'};
  static const uint8_t kNonce[kNonceBytes] = {0x00, 0x00, 0x00, 0x01,
                                              0x00, 0x00, 0x00, 0x00,
                                              0x00, 0x00, 0x00, 0x01};
  static const uint8_t kAad[] = {'P', 'L', 'H', 'B', 0x01};
  static const uint8_t kPlaintext[] = {'H', 'y', 'p', 'e', 'r', 'B', 'e', 'a',
                                       'm', '-', 'G', 'C', 'M', '-', 'O', 'K'};

  std::vector<uint8_t> key;
  std::vector<uint8_t> ciphertext_and_tag;
  std::vector<uint8_t> decrypted;

  if (!DeriveKeyHkdfSha256(
          std::vector<uint8_t>(kIkm, kIkm + sizeof(kIkm)),
          std::vector<uint8_t>(kSalt, kSalt + sizeof(kSalt)),
          std::vector<uint8_t>(kInfo, kInfo + sizeof(kInfo)), &key) ||
      key.size() != kKeyBytes) {
    return false;
  }

  std::vector<uint8_t> nonce(kNonce, kNonce + sizeof(kNonce));
  std::vector<uint8_t> aad(kAad, kAad + sizeof(kAad));
  std::vector<uint8_t> plaintext(kPlaintext, kPlaintext + sizeof(kPlaintext));

  bool ok = false;
  if (Aes256GcmEncrypt(key, nonce, aad, plaintext, &ciphertext_and_tag) &&
      ciphertext_and_tag.size() == plaintext.size() + kTagBytes &&
      Aes256GcmDecrypt(key, nonce, aad, ciphertext_and_tag, &decrypted) &&
      decrypted == plaintext) {
    // Flip a ciphertext/tag byte and confirm authentication fails.
    ciphertext_and_tag[0] ^= 0x01;
    std::vector<uint8_t> tampered_out;
    ok = !Aes256GcmDecrypt(key, nonce, aad, ciphertext_and_tag, &tampered_out);
  }

  if (!key.empty()) {
    SecureZeroMemory(key.data(), key.size());
  }
  if (!decrypted.empty()) {
    SecureZeroMemory(decrypted.data(), decrypted.size());
  }
  return ok;
}

}  // namespace hyperbeam_crypto
