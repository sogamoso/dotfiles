import Carbon

// Print how many keyboard sources are enabled, then the current one's ID, on
// two lines. One run gives the bar both, since every run of this binary is a
// process start the WindowServer and loginwindow have to handle.
let filter = [
  kTISPropertyInputSourceCategory!: kTISCategoryKeyboardInputSource!,
  kTISPropertyInputSourceIsSelectCapable!: true,
] as CFDictionary
let list = TISCreateInputSourceList(filter, false).takeRetainedValue() as NSArray
print(list.count)

let src = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
let id = unsafeBitCast(TISGetInputSourceProperty(src, kTISPropertyInputSourceID), to: CFString.self) as String
print(id)
