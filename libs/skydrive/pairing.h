#pragma once
// Shared wire format. The signaling service sees the single-use invitation,
// never the independent 256-bit secret or the QR-pinned host signing key.
#include <openssl/crypto.h>
#include <openssl/evp.h>
#include <openssl/hmac.h>
#include <openssl/rand.h>
#include <algorithm>
#include <climits>
#include <memory>
#include <stdexcept>
#include <string>
#include <string_view>

namespace skydrive {
// The original wire labels, signed prefixes and key derivation inputs are
// protocol constants. Changing them would break previously paired devices.
inline void Require(bool ok) {
  if (!ok) throw std::runtime_error("Invalid SkyDrive pairing");
}
inline std::string Hex(std::string_view data) {
  constexpr char alphabet[] = "0123456789abcdef";
  std::string out;
  for (unsigned char b : data) {
    out += alphabet[b >> 4];
    out += alphabet[b & 15];
  }
  return out;
}
inline std::string Bytes(std::string_view hex, size_t length) {
  Require(hex.size() == length * 2);
  auto nibble = [](char c) {
    Require((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f'));
    return c <= '9' ? c-'0' : c-'a'+10;
  };
  std::string out;
  for (size_t i=0; i<hex.size(); i+=2)
    out += static_cast<char>(nibble(hex[i])*16 + nibble(hex[i+1]));
  return out;
}
inline std::string Random(size_t length = 32) {
  Require(length <= INT_MAX);
  std::string value(length, 0);
  Require(RAND_bytes(reinterpret_cast<unsigned char*>(value.data()), static_cast<int>(length)) == 1);
  return Hex(value);
}
inline std::string Mac(std::string_view key, const std::string& message) {
  Require(key.size() <= INT_MAX);
  unsigned char out[32];
  unsigned int length = 0;
  Require(HMAC(EVP_sha256(), key.data(), static_cast<int>(key.size()),
          reinterpret_cast<const unsigned char*>(message.data()), message.size(),
          out, &length) && length == 32);
  return Hex({reinterpret_cast<char*>(out), length});
}
inline bool Equal(const std::string& a, const std::string& b) {
  return !a.empty() && a.size() == b.size() && CRYPTO_memcmp(a.data(), b.data(), a.size()) == 0;
}
inline std::string Transcript(const std::string& challenge, const std::string& phone,
                              const std::string& signature) {
  Bytes(challenge,32); Bytes(phone,32); Bytes(signature,64);
  return "SkyRelay/1/" + challenge + "/" + phone + "/" + signature;
}
// Only after explicit trust. Encrypt the six-byte signaling login to the
// scanner in addition to transport security. It cannot authorize a session
// without a fresh signature from the trusted device.
inline std::string Credential(bool seal, const std::string& secret, const std::string& input) {
  Bytes(secret,32);
  Require(input.size() == (seal ? 6 : 68));
  auto key = Bytes(Mac(secret, "SkyRelay/1/return"),32);
  auto payload = seal ? Bytes(Random(12),12) + std::string(22,0) : Bytes(input,34);
  std::unique_ptr<EVP_CIPHER_CTX,decltype(&EVP_CIPHER_CTX_free)> ctx(EVP_CIPHER_CTX_new(), EVP_CIPHER_CTX_free);
  auto* bytes = reinterpret_cast<unsigned char*>(payload.data());
  unsigned char buffer[32] = {};
  int n = 0, tail = 0;
  Require(ctx && EVP_CipherInit_ex(ctx.get(),EVP_aes_256_gcm(),nullptr,
          reinterpret_cast<unsigned char*>(key.data()), bytes, seal) == 1);
  if (!seal) Require(EVP_CIPHER_CTX_ctrl(ctx.get(),EVP_CTRL_GCM_SET_TAG,16,bytes+18)==1);
  Require(EVP_CipherUpdate(ctx.get(),buffer,&n,seal ?
          reinterpret_cast<const unsigned char*>(input.data()) : bytes+12,6)==1 && n==6);
  Require(EVP_CipherFinal_ex(ctx.get(),buffer+n,&tail)==1 && !tail);
  if (!seal) return {reinterpret_cast<char*>(buffer),6};
  std::copy_n(buffer,6,bytes+12);
  Require(EVP_CIPHER_CTX_ctrl(ctx.get(),EVP_CTRL_GCM_GET_TAG,16,bytes+18)==1);
  return Hex(payload);
}
} // namespace skydrive
