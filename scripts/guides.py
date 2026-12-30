"""The guides of the website, written by make-site.py. The text is HTML."""
GUIDES = [
dict(
    slug="android-not-showing-up-on-mac", date="2026-12-27",
    title="Android Not Showing Up on Mac? 6 Ways to Fix It",
    desc="Your Android phone doesn't show up on your Mac? Find out in a minute if it's the cable, a phone setting or macOS, and fix it step by step.",
    h1="Android not showing up on your Mac? How to fix it",
    link="Android not showing up on Mac", about="Find out if it's the cable, a phone setting or macOS.",
    body="""
<p class="lead">Usually nothing is broken. Finder can't open an Android phone by itself: the phone has to be set to “File transfer”, and the Mac needs an app that can read it. If you have both and still see nothing, it's often the cable.</p>
<h2 id="detect">First, check whether your Mac detects the phone</h2>
<p>This tells you where to look, and takes a minute:</p>
<ol><li>Plug the phone into the Mac and unlock it.</li><li>Hold the <b>Option</b> key, open the Apple menu and choose <b>System Information</b>.</li><li>Select <b>USB</b> in the sidebar and look for your phone's name or brand.</li></ol>
<p><b>If it's not on the list</b>, the Mac isn't receiving any data. Start with fixes 1 and 2. <b>If it is on the list</b>, the cable works: go straight to fix 3.</p>
<h2>1. Try another cable, then another port</h2>
<p>Some USB cables only carry power. The phone charges, so the cable looks fine, but the Mac never finds out there is a phone. Use the cable that came with the phone, or one you have already used to copy files. If you go through a hub or an adapter, connect the phone directly to the Mac to rule it out.</p>
<h2>2. Allow the phone to connect to your Mac</h2>
<p>Mac laptops with Apple silicon can ask before they let a new accessory connect. If you clicked <b>Don't Allow</b>, the phone still charges, but the Mac ignores it. Unlock the Mac, unplug the phone, plug it in again and click <b>Allow</b>.</p>
<p>No question on the screen? Open <b>System Settings → Privacy &amp; Security</b> and look for <b>Allow accessories to connect</b>. Apple explains each option in <a href="https://support.apple.com/102282">its support page</a>.</p>
<h2>3. Set the phone to “File transfer”</h2>
<p>Most Android phones only charge when you plug them in, and don't share anything until you say so:</p>
<ol><li>Unlock the phone.</li><li>Swipe down from the top of the screen and tap the USB notification, something like “Charging this device via USB”.</li><li>Choose <b>File transfer</b>. On Samsung phones it is called <b>Transferring files / Android Auto</b>.</li></ol>
<p>Can't find the notification? See <a href="android-only-charging-when-connected-to-mac.html">what to do when Android is only charging</a>.</p>
<h2>4. Open an app that can read Android</h2>
<p>Android shares its files over USB with a protocol called MTP, and Finder doesn't support it. That's why the phone doesn't appear on the desktop or in the sidebar, even when everything else is right.</p>
<p>We made <a href="./">CableToMac</a> for this. It's free and open source. Open it, plug in the phone, and you see your photos and files. The phone also appears in Finder, under Locations. If something is missing, such as unlocking the phone or choosing “File transfer”, the app tells you.</p>
{shot:connect-android-to-mac|An Android phone showing up on a Mac in CableToMac}
<h2>5. Close other apps that use the phone</h2>
<p>Only one app at a time can talk to the phone. If you have another program for Android phones open, quit it completely, including its menu bar icon, and plug the phone in again.</p>
<h2>6. Restart the phone and the Mac</h2>
<p>It's a cliché, but USB connections do get stuck. Unplug the cable, restart both, unlock the phone and connect it again.</p>
<h2>Still not showing up?</h2>
<p>Try the phone and the same cable on another computer. If it doesn't appear there either, the problem is likely the cable or the phone's port, where pocket lint is a common culprit. If it only fails with CableToMac, <a href="https://github.com/gonzaroman/ConnectAndroidMac/issues">tell us which phone you have</a> and we'll look into it.</p>
"""),
dict(
    slug="transfer-photos-from-android-to-mac", date="2026-12-27", changed="2026-12-30",
    title="How to Transfer Photos from Android to Mac with USB",
    desc="Transfer photos and videos from Android to Mac with a USB cable: import only the new ones, choose a few, or add them to the Photos app. Step by step.",
    h1="How to transfer photos from Android to Mac with a USB cable",
    link="How to transfer photos from Android to Mac with USB", about="All of them, only the new ones, or just a few.",
    body="""
<p class="lead">Connect the phone to the Mac with a USB cable, choose “File transfer” on the phone, and click <b>Import new</b> in CableToMac, a free app for the Mac. Your photos and videos are copied at their original quality, without uploading them anywhere or installing anything on the phone.</p>
<h2>Before you start</h2>
<ul><li>A Mac with macOS 14 or later.</li><li>A USB cable that carries data. Some only charge.</li><li><a href="./#install">CableToMac</a>, our free and open source app. Finder can't read an Android phone by itself. The first time you open it, macOS may ask you to allow it; the <a href="./#install">install steps</a> explain how.</li></ul>
<h2>Which USB cable do you need?</h2>
<p>One that fits both ends and carries data. Most recent Android phones and Macs have USB-C, so a USB-C to USB-C cable is enough. If your cable ends in the older, rectangular USB-A plug and your Mac only has USB-C, you need an adapter. The cable that came with the phone is a good first choice. If the phone charges but the Mac never sees it, <a href="android-not-showing-up-on-mac.html">try another cable</a> before anything else.</p>
<h2>Import all your new photos over USB</h2>
<ol><li>Open CableToMac and plug the phone into the Mac.</li><li>Unlock the phone, swipe down, tap the USB notification and choose <b>File transfer</b>.</li><li>Wait for your phone to appear, and click <b>Import new</b>.</li></ol>
{shot:connect-android-to-mac|The Import new button in CableToMac, with an Android phone connected to a Mac}
<p>The first time, it copies everything in the phone's camera folder. After that, it remembers what it has copied and brings only what's new, so you don't end up with duplicates.</p>
<h2>Where are the photos on the Mac?</h2>
<p>In your <b>Pictures</b> folder, in one subfolder per month: <code>2026-11</code>, <code>2026-12</code> and so on. To use another folder or an external drive, click the gear in CableToMac and choose the folder for photos.</p>
<h2>Transfer only some photos</h2>
<p>Open <b>Photos</b> in the sidebar. You see the whole gallery sorted by month, and you can filter by album, or show only photos or only videos. Pick the ones you want and drag them to the desktop or any folder. Pictures from WhatsApp are here too, although “Import new” leaves them out.</p>
{shot:transfer-photos-from-android-to-mac|Android photos sorted by month on a Mac, ready to choose and copy}
<h2>Add them to the Photos app</h2>
<p>If you keep your pictures in Apple's Photos app, import them to a folder first. Then open Photos, choose <b>File → Import</b> and select that folder. By default, Photos makes its own copy, so check they are there before you delete the ones in the folder.</p>
<h2>Copy photos with Finder</h2>
<p>While the phone is connected, it also appears in Finder under <b>Locations</b>, like a USB drive. Photos taken with the camera are usually in <code>DCIM/Camera</code>. Select them and drag them wherever you like.</p>
<h2>What about long videos?</h2>
<p>They copy the same way, even over 4 GB. In our test, a 4.4 GB file took about two minutes from a Xiaomi Mi 10 Lite 5G, at 39 MB/s. Your speed depends on the phone and the cable. You can also play a video without copying it, to check it's the one you want.</p>
<h2>Free up space on the phone afterwards</h2>
<p>Open a few of the copied photos and videos on the Mac before you delete anything, and keep a second copy of what matters to you. Files deleted over USB don't go to a trash folder on the phone: they are gone. CableToMac always asks first.</p>
<h2>The phone doesn't appear?</h2>
<p>See <a href="android-not-showing-up-on-mac.html">how to fix an Android phone that doesn't show up on a Mac</a>, or what to do if it's <a href="android-only-charging-when-connected-to-mac.html">only charging</a>.</p>
"""),
dict(
    slug="android-only-charging-when-connected-to-mac", date="2026-12-27",
    title="Android Only Charging When Connected to Mac? Fix It",
    desc="Your Android phone charges from the Mac but doesn't share its files? Turn on File transfer in three taps, and make it the default if you want.",
    h1="Android only charging when connected to a Mac? Fix it in three taps",
    link="Android only charging when connected to Mac", about="Three taps on the phone, and how to skip them next time.",
    body="""
<p class="lead">It's normal. To protect your files, most Android phones only charge when you plug them into a computer. You have to tell the phone that this time you want to share them.</p>
<h2>Turn on File transfer</h2>
<ol><li>With the cable connected, <b>unlock the phone</b>.</li><li><b>Swipe down</b> from the top of the screen and tap the USB notification, something like “Charging this device via USB”. You may have to tap it twice.</li><li>Choose <b>File transfer</b>.</li></ol>
<p>The phone keeps charging while it shares files.</p>
{shot:android-only-charging-on-mac|CableToMac showing the steps to turn on File transfer on an Android phone that is only charging}
<h2>The name changes with the brand</h2>
<ul><li><b>Pixel and many others:</b> “File transfer” or “File transfer / Android Auto”.</li><li><b>Samsung Galaxy:</b> “Transferring files / Android Auto”.</li><li><b>Older phones:</b> it may say “MTP” or “Media device”.</li></ul>
<p>Don't choose “PTP” or “Transferring images” if you want all your files: it's meant for photos only.</p>
<h2>The USB notification doesn't appear</h2>
<ol><li>Look at the bottom of the notifications, among the silent ones. It's often there, folded.</li><li>Open the phone's Settings and search for <b>USB</b> while the cable is connected.</li><li>If there is no USB option anywhere, the phone only sees a charger. Change the cable: <b>some carry power but no data</b>. Then try another port, without a hub.</li><li>On a Mac laptop with Apple silicon, check that you allowed the accessory to connect, in <b>System Settings → Privacy &amp; Security</b>.</li></ol>
<h2>Make File transfer the default</h2>
<p>If you connect the phone often, you can skip the three taps:</p>
<ol><li>In the phone's Settings, open <b>About phone</b> and tap <b>Build number</b> seven times. This shows the developer options. On some phones it's in another section, and on Xiaomi you tap the OS version instead.</li><li>Search Settings for <b>Default USB configuration</b>.</li><li>Choose <b>File transfer</b>.</li></ol>
<p>Think about it first: from then on, the phone can offer its files to any computer you plug it into. If you use chargers or computers that aren't yours, it's safer to leave it as it was. You don't need to turn on USB debugging.</p>
<h2>File transfer is on, but the Mac still shows nothing</h2>
<p>That's expected as well: Finder can't read Android phones, so the Mac needs an app. <a href="./">CableToMac</a> is ours, free and open source. It notices when a phone is only charging, shows you what to tap, and opens your photos and files as soon as you do.</p>
<p>If you already have it and the phone doesn't appear, go through <a href="android-not-showing-up-on-mac.html">the six fixes for an Android phone that doesn't show up on a Mac</a>.</p>
"""),
]
