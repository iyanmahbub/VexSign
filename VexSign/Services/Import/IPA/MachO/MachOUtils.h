//  MachOUtils.h
//  VexSign

@import Darwin;
@import Foundation;
@import MachO;

NSString *LCPatchMachOFixupARM64eSlice(const char *path);
NSString *LCPatchMachOForSDK26(const char *path);
NSString *LCThinMachOToARM64(const char *path);
