#pragma once
#import <CoreImage/CoreImage.h>
#include <vector>
#include <cstring>
#include <string>

namespace skydrive {
inline std::vector<uint8_t> MakePairingQR(const std::string& payload, unsigned& side) {
  @autoreleasepool {
    CIFilter* filter = [CIFilter filterWithName:@"CIQRCodeGenerator"];
    [filter setValue:[NSData dataWithBytes:payload.data() length:payload.size()] forKey:@"inputMessage"];
    [filter setValue:@"M" forKey:@"inputCorrectionLevel"];
    CIImage* image = filter.outputImage;
    if (!image || image.extent.size.width > 200 || image.extent.size.width < 21) return {};
    unsigned n = image.extent.size.width;
    CIContext* context = [CIContext contextWithOptions:@{kCIContextUseSoftwareRenderer:@YES}];
    if (!context) return {};
    std::vector<uint8_t> raw(n*n*4);
    [context render:image toBitmap:raw.data() rowBytes:n*4 bounds:image.extent
              format:kCIFormatRGBA8 colorSpace:nil];
    side = n+8;
    std::vector<uint8_t> result(side*side*4,255);
    for (unsigned y=0; y<n; ++y) {
      // Core Image uses a lower-left origin. Emit top-down Slint pixels.
      std::memcpy(result.data()+((y+4)*side+4)*4, raw.data()+(n-y-1)*n*4, n*4);
    }
    return result;
  }
}
} // namespace skydrive
