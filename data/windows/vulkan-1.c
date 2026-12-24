//
//  vulkan-1.c
//  EncoreDesktop
//
//  Created by Dhimant Soni on 12/25/26.
//

// Stands in for the Vulkan loader. libmpv needs a vulkan-1.dll to load at all, but only PCs whose
// graphics driver installs one have it. libmpv calls it just to show video, and Encore plays only
// audio, so this one says there's no Vulkan. These are all the functions libmpv takes from it.

#define EXPORT __declspec(dllexport)
#define VK_ERROR_INCOMPATIBLE_DRIVER (-9)

EXPORT void *vkGetInstanceProcAddr(void *instance, const char *name) { return 0; }
EXPORT int vkEnumeratePhysicalDevices(void *instance, unsigned *count, void *devices) {
    if (count) *count = 0;
    return VK_ERROR_INCOMPATIBLE_DRIVER;
}
EXPORT void vkGetPhysicalDeviceProperties(void *device, void *properties) {}
EXPORT void vkGetPhysicalDeviceProperties2(void *device, void *properties) {}
EXPORT int vkGetPhysicalDeviceDisplayPropertiesKHR(void *device, unsigned *count, void *properties) {
    if (count) *count = 0;
    return VK_ERROR_INCOMPATIBLE_DRIVER;
}
EXPORT int vkGetPhysicalDeviceDisplayPlanePropertiesKHR(void *device, unsigned *count, void *properties) {
    if (count) *count = 0;
    return VK_ERROR_INCOMPATIBLE_DRIVER;
}
EXPORT int vkGetDisplayPlaneSupportedDisplaysKHR(void *device, unsigned plane, unsigned *count, void *displays) {
    if (count) *count = 0;
    return VK_ERROR_INCOMPATIBLE_DRIVER;
}
EXPORT int vkGetDisplayModePropertiesKHR(void *device, unsigned long long display, unsigned *count, void *properties) {
    if (count) *count = 0;
    return VK_ERROR_INCOMPATIBLE_DRIVER;
}
EXPORT int vkCreateDisplayPlaneSurfaceKHR(void *instance, const void *info, const void *allocator, void *surface) {
    return VK_ERROR_INCOMPATIBLE_DRIVER;
}
