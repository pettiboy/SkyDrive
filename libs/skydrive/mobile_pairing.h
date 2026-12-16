#pragma once
#include "pairing.h"
#include "../controller/include/mobile_device_trust.h"
#include <nlohmann/json.hpp>

namespace skydrive {
using PhoneIdentity = crossdesk::mobile_controller::DeviceTrustIdentity;
// The identity signs the host challenge. A fresh scan must also prove that
// this phone saw the QR. A returning device proves its saved signing key.
inline std::string PhoneProof(const PhoneIdentity& identity, std::string_view challenge,
                              const std::string& id, const std::string& name,
                              const std::string& attempt, const std::string& secret) {
  Require(challenge.size() <= 4096);
  auto response = identity.ChallengeResponse(challenge, id, name);
  Require(response && !response->empty());
  auto proof = nlohmann::json::parse(*response);
  auto transcript = Transcript(proof.at("nonce"), attempt, proof.at("signature"));
  proof["skyrelay_nonce"] = attempt;
  proof["skyrelay_scan"] = secret.empty() ? "" : Mac(secret, transcript);
  return proof.dump();
}

struct Admission {
  bool control;
  std::string credential;
  ~Admission() { PhoneIdentity::ClearSecret(credential); }
};

inline Admission VerifyAdmission(const nlohmann::json& message,
                                 const std::string& macKey,
                                 const std::string& attempt,
                                 const std::string& secret) {
  Require(message.at("type") == "skyrelay_admit");
  const auto ticket = message.at("ticket").get<std::string>();
  const bool control = message.at("control").get<bool>();
  const std::string payload = "SkyRelay/admit/" + attempt + "/" +
                              (control ? "control/" : "view/") + ticket;
  Require(PhoneIdentity::VerifySignature(macKey, payload, message.at("signature")));
  return {control, ticket.empty() ? std::string{} : Credential(false, secret, ticket)};
}
} // namespace skydrive
