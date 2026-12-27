// The sidebar's list has no modern replacement: LSSharedFileList is deprecated but works on macOS 27.
// In C because its position constants are not real objects, and Swift crashes when it retains them.
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#include "FinderSidebar.h"
#include <CoreServices/CoreServices.h>

/// Marks our entries: once the phone is gone, their path can't be found out any more.
#define MARK CFSTR("com.gonzalo.connectandroidmac.phone")

static bool isMarked(LSSharedFileListItemRef item) {
    CFTypeRef mark = LSSharedFileListItemCopyProperty(item, MARK);
    if (mark) CFRelease(mark);
    return mark != NULL;
}

static CFStringRef copyPath(LSSharedFileListItemRef item) {
    CFURLRef url = LSSharedFileListItemCopyResolvedURL(item, kLSSharedFileListNoUserInteraction | kLSSharedFileListDoNotMountVolumes, NULL);
    if (!url) return NULL;
    CFStringRef path = CFURLCopyFileSystemPath(url, kCFURLPOSIXPathStyle);
    CFRelease(url);
    return path;
}

/// Removes our entries inside `parent`, and those whose phone is gone.
static void removeInside(LSSharedFileListRef list, CFStringRef parent) {
    UInt32 seed;
    CFArrayRef items = LSSharedFileListCopySnapshot(list, &seed);
    if (!items) return;
    for (CFIndex i = 0; i < CFArrayGetCount(items); i++) {
        LSSharedFileListItemRef item = (LSSharedFileListItemRef)CFArrayGetValueAtIndex(items, i);
        CFStringRef path = copyPath(item);
        if ((path && CFStringHasPrefix(path, parent)) || isMarked(item)) LSSharedFileListItemRemove(list, item);
        if (path) CFRelease(path);
    }
    CFRelease(items);
}

bool FinderSidebarAdd(CFURLRef folder, CFStringRef name) {
    LSSharedFileListRef list = LSSharedFileListCreate(NULL, kLSSharedFileListFavoriteVolumes, NULL);
    if (!list) return false;
    // An entry from another connection stays in the list but Finder doesn't show it: always a new one.
    CFStringRef path = CFURLCopyFileSystemPath(folder, kCFURLPOSIXPathStyle);
    removeInside(list, path);
    CFRelease(path);
    // The mark goes in while adding: set afterwards, macOS drops it because the folder is not a disk yet.
    const void *keys[] = {MARK}, *values[] = {kCFBooleanTrue};
    CFDictionaryRef mark = CFDictionaryCreate(NULL, keys, values, 1, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    LSSharedFileListItemRef item = LSSharedFileListInsertItemURL(list, kLSSharedFileListItemLast, name, NULL, folder, mark, NULL);
    CFRelease(mark);
    if (item) CFRelease(item);
    CFRelease(list);
    return item != NULL;
}

void FinderSidebarRemoveInside(CFStringRef parent) {
    LSSharedFileListRef list = LSSharedFileListCreate(NULL, kLSSharedFileListFavoriteVolumes, NULL);
    if (!list) return;
    removeInside(list, parent);
    CFRelease(list);
}
