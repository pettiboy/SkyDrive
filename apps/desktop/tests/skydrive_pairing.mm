#import <Foundation/Foundation.h>
#include "platform/macos/gui/runtime/skydrive_qr.h"
#include "runtime/trusted_devices.h"
#include "mobile_device_trust.h"
#include "libs/skydrive/mobile_pairing.h"
#include <cassert>
#include <fstream>
#include <iostream>

int main(int argc, char** argv) {
  using namespace crossdesk;
  using Phone = mobile_controller::DeviceTrustIdentity;
  assert(argc == 2);
  auto directory = std::filesystem::path(argv[1]);
  TrustedDevices host(directory/"trust",directory/"trust");
  Phone phone(Phone::GeneratePrivateKey());
  const auto nonce = TrustedDevices::Nonce();
  const auto attempt = skydrive::Random(), secret = skydrive::Random();
  const auto challenge = nlohmann::json{{"type","device_trust_challenge"},
      {"version",1},{"nonce",nonce}}.dump();
  auto proof = nlohmann::json::parse(skydrive::PhoneProof(phone,challenge,"987654321","Test phone",attempt,secret));
  auto verified = TrustedDevices::Verify(proof,nonce);
  assert(verified && !TrustedDevices::Verify(proof,TrustedDevices::Nonce()));
  TrustedDevices legacy(directory/"legacy",directory/"old-cache");
  legacy.Add(*verified);
  TrustedDevices login(directory/"legacy",directory/"old-cache");
  assert(login.PublicKey() == legacy.PublicKey() && login.Contains(verified->public_key));
  assert(host.PublicKey() != login.PublicKey() && !host.Contains(verified->public_key));
  auto transcript = skydrive::Transcript(nonce,attempt,proof.at("signature"));
  assert(!skydrive::Equal(skydrive::Mac(secret,transcript),skydrive::Mac(skydrive::Random(),transcript)));
  assert(proof.at("skyrelay_scan") == skydrive::Mac(secret,transcript));
  auto returning = nlohmann::json::parse(skydrive::PhoneProof(phone,challenge,"987654321","iPhone",attempt,""));
  assert(returning.at("skyrelay_scan") == "" && TrustedDevices::Verify(returning,nonce));
  host.Add(*verified);
  TrustedDevices reopened(directory/"trust",directory/"trust");
  assert(reopened.PublicKey() == host.PublicKey() && reopened.Contains(verified->public_key));
  assert(host.Contains(verified->public_key));
  const auto ticket = skydrive::Credential(true,secret,"Ab123z");
  auto message = "SkyRelay/admit/" + attempt + "/control/" + ticket;
  auto signature = host.Sign(message);
  nlohmann::json approval = {{"type","skyrelay_admit"},{"ticket",ticket},
                             {"control",true},{"signature",signature}};
  auto admission = skydrive::VerifyAdmission(approval,host.PublicKey(),attempt,secret);
  assert(admission.control && admission.credential == "Ab123z");
  try { skydrive::VerifyAdmission(approval,host.PublicKey(),skydrive::Random(),secret); assert(false); }
  catch (std::runtime_error&) {}
  approval["control"] = false;
  try { skydrive::VerifyAdmission(approval,host.PublicKey(),attempt,secret); assert(false); }
  catch (std::runtime_error&) {}
  assert(Phone::VerifySignature(host.PublicKey(),message,signature));
  assert(!Phone::VerifySignature(host.PublicKey(),message+"x",signature));
  assert(skydrive::Credential(false,secret,ticket)=="Ab123z");
  auto bad = ticket;
  bad.back() = bad.back()=='0'?'1':'0';
  try { skydrive::Credential(false,secret,bad); assert(false); } catch (std::runtime_error&) {}
  host.Remove(verified->public_key);
  assert(!host.Contains(verified->public_key));
  const auto wire = "SKY1|123456789|ABCDEF23|1777777777|"+host.PublicKey()+"|"+secret+"|"+skydrive::Hex("Alex’s Mac");
  unsigned side=0;
  auto pixels=skydrive::MakePairingQR(wire,side);
  assert(side && pixels.size()==side*side*4);
  std::ofstream(directory/"qr.rgba",std::ios::binary).write(reinterpret_cast<char*>(pixels.data()),pixels.size());
  std::ofstream(directory/"expected.txt") << wire;
  std::cout << "PASS: device proof, admission, credential sealing, tamper rejection and revocation\n";
}
