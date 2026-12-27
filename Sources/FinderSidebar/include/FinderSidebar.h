#pragma once
#include <CoreFoundation/CoreFoundation.h>
#include <stdbool.h>

/// Adds a folder to the Locations in Finder's sidebar.
bool FinderSidebarAdd(CFURLRef _Nonnull folder, CFStringRef _Nonnull name);
/// Removes the entries added by this app: marked, or pointing inside `parent`. Touches no other.
void FinderSidebarRemoveInside(CFStringRef _Nonnull parent);
