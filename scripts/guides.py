"""The guides of the website, written by make-site.py. The text is HTML."""
GUIDES = [
dict(
    slug="android-not-showing-up-on-mac", date="2026-12-27", changed="2027-01-01",
    title="Android Phone Not Showing Up on Mac? 6 Ways to Fix It",
    desc="Android phone not showing up on your Mac when plugged in? Find out in a minute if it's the cable, a phone setting or macOS, and fix it step by step.",
    h1="Android phone not showing up on your Mac? How to fix it",
    link="Android phone not showing up on Mac", about="Find out if it's the cable, a phone setting or macOS.",
    body="""
<p class="lead">If your Android phone is plugged in and your Mac shows nothing, usually nothing is broken. Finder can't open an Android phone by itself: the phone has to be set to “File transfer”, and the Mac needs an app that can read it. If you have both and still see nothing, it's often the cable.</p>
<h2>Plugged in, but not showing up: what it usually is</h2>
<ul><li><b>The phone charges and shows a USB notification:</b> it isn't sharing its files yet. Go to fix 3.</li><li><b>It charges, but there's no notification:</b> the cable probably carries only power. Go to fix 1.</li><li><b>It doesn't even charge:</b> it's the cable or the port. Go to fix 1.</li><li><b>“File transfer” is on and Finder is still empty:</b> that's normal on a Mac. Go to fix 4.</li></ul>
<h2 id="detect">Check whether your Mac detects the phone</h2>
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
dict(
    slug="transfer-files-from-mac-to-android", date="2027-01-01",
    title="How to Transfer Files from Mac to Android with USB",
    desc="Copy music, movies, documents and folders from your Mac to an Android phone with a USB cable. Where to put each file so the phone finds it.",
    h1="How to transfer files from Mac to Android with a USB cable",
    link="How to transfer files from Mac to Android", about="Music, movies and documents, and where to put them.",
    body="""
<p class="lead">Connect the phone with a USB cable, choose “File transfer” on it, and drag the files from Finder to CableToMac, a free app for the Mac. Files over 4 GB work too, and nothing is uploaded to the internet.</p>
<h2>Connect the phone</h2>
<ol><li>Install <a href="./#install">CableToMac</a>. Finder can't open an Android phone by itself.</li><li>Plug the phone into the Mac with a cable that carries data, and unlock it.</li><li>Swipe down on the phone, tap the USB notification and choose <b>File transfer</b>.</li></ol>
<h2>Copy your files</h2>
<ol><li>In CableToMac, open <b>Files</b> in the sidebar.</li><li>Go into the folder where you want them. To make a new one, click <b>New folder</b>.</li><li>Drag the files or folders from Finder onto the window.</li></ol>
{shot:android-file-manager-for-mac|The folders of an Android phone in CableToMac, ready to receive files from a Mac}
<p>Wait until it finishes before you unplug the cable. If you disconnect halfway, that file will be incomplete.</p>
<h2>Where to put each thing</h2>
<p>Phone apps look in certain folders. If you use these, your files will show up by themselves:</p>
<ul><li><b>Music:</b> <code>Music</code>, with one folder per album if you like.</li><li><b>Movies and series:</b> <code>Movies</code>.</li><li><b>Photos:</b> <code>Pictures</code>. They appear in the gallery as another album.</li><li><b>PDFs and documents:</b> <code>Documents</code> or <code>Download</code>.</li><li><b>Ringtones:</b> <code>Ringtones</code>. Then choose yours in the phone's sound settings.</li></ul>
<h2>Or do it from Finder</h2>
<p>While the phone is connected, it also appears in Finder under <b>Locations</b>, like a USB drive. You can copy and paste, or save a document directly to the phone from any app.</p>
<h2>I copied it, but I can't find it on the phone</h2>
<ul><li><b>Open the phone's file manager</b>, usually called Files or My Files, and go to the folder where you put it.</li><li><b>Give the gallery or the music app a minute.</b> Android has to index the new files. Closing the app and opening it again helps, and so does restarting the phone.</li><li><b>Check the format.</b> If a movie doesn't open, try another video app before you copy it again.</li></ul>
<h2>“Android doesn't allow changes here”</h2>
<p>Android protects some places, such as the folders where apps keep their own files. Use the folders above and open the file from the app.</p>
<h2>How long does it take?</h2>
<p>In our test with a Xiaomi Mi 10 Lite 5G, a 4.4 GB file was copied from the Mac to the phone at 24 MB/s, about three minutes. It depends on the phone and the cable.</p>
<h2>Going the other way?</h2>
<p>See <a href="transfer-photos-from-android-to-mac.html">how to transfer photos from Android to Mac</a>. And if the phone doesn't appear, <a href="android-not-showing-up-on-mac.html">start here</a>.</p>
"""),
dict(
    slug="transfer-whatsapp-photos-from-android-to-mac", date="2027-01-01",
    title="Transfer WhatsApp Photos from Android to Mac by USB",
    desc="Copy all your WhatsApp photos, videos and documents from an Android phone to your Mac with a USB cable. Where the folder is and what to do if it's empty.",
    h1="How to transfer WhatsApp photos from Android to Mac",
    link="How to transfer WhatsApp photos to a Mac", about="Where the folder is, and how to copy it whole.",
    body="""
<p class="lead">WhatsApp keeps its photos in its own folder, not with the ones from your camera. That's why they're often missing when you copy your photos to a computer. With a USB cable you can copy all of them at once.</p>
<h2>Pick the ones you want</h2>
<ol><li>Install <a href="./#install">CableToMac</a>, our free app, and connect the phone with the cable.</li><li>On the phone, tap the USB notification and choose <b>File transfer</b>.</li><li>In CableToMac, open <b>Photos</b>. Use the album menu to see only the ones from WhatsApp.</li><li>Select them and drag them to a folder on your Mac.</li></ol>
{shot:transfer-photos-from-android-to-mac|The photo gallery of an Android phone on a Mac, where you can filter by album}
<p>The <b>Import new</b> button only brings the photos from the camera, so it doesn't fill your Mac with memes.</p>
<h2>Copy the whole folder</h2>
<p>To save everything, open <b>Files</b> in CableToMac and go to:</p>
<p><code>Android/media/com.whatsapp/WhatsApp/Media</code></p>
<p>Inside there's a folder for each type:</p>
<ul><li><b>WhatsApp Images:</b> photos.</li><li><b>WhatsApp Video:</b> videos.</li><li><b>WhatsApp Documents:</b> PDFs and other files.</li><li><b>WhatsApp Voice Notes:</b> voice messages.</li></ul>
<p>Drag the ones you want to your Mac. The pictures you sent are in a folder called <code>Sent</code>, inside each of them.</p>
<p>On older phones, the folder may be <code>WhatsApp/Media</code>, directly in the internal storage.</p>
<h2>A photo isn't there</h2>
<ul><li><b>It was never downloaded.</b> If it looks blurry in the chat with an arrow on top, open it on the phone first.</li><li><b>It was deleted from the phone</b>, perhaps by a cleaning app.</li><li><b>It was sent to be viewed once.</b> Those aren't saved.</li></ul>
<h2>Does this copy my chats?</h2>
<p>No, only the files. The messages are in an encrypted backup that you can only open with WhatsApp. To keep one conversation, open it on the phone and use the menu option to export the chat.</p>
<h2>Free up space on the phone</h2>
<p>WhatsApp videos can take up many gigabytes. Once they're on your Mac, open a few to check them, and then delete them from the phone. Deleted files don't go to any trash, and they'll stop opening in the chat too.</p>
<p>It's also worth looking at <b>Settings → Storage and data</b> in WhatsApp, where you can choose what it downloads by itself.</p>
<h2>And the photos from the camera?</h2>
<p>See <a href="transfer-photos-from-android-to-mac.html">how to transfer photos from Android to Mac with USB</a>.</p>
"""),
dict(
    slug="back-up-android-phone-to-mac", date="2027-01-01",
    title="How to Back Up an Android Phone to a Mac with USB",
    desc="Make a copy of your Android phone's photos, videos and files on your Mac with a cable. What it includes, what it doesn't and how to save the rest.",
    h1="How to back up an Android phone to a Mac",
    link="How to back up an Android phone to a Mac", about="What you can copy by cable, and how to save the rest.",
    body="""
<p class="lead">With a USB cable you can copy your photos, videos, music and documents to your Mac. Apps, messages and settings are different: Android doesn't let a computer copy them, and they need Google's backup. For a complete copy, do both.</p>
<h2>Part 1: your files, to the Mac</h2>
<h3>The photos and videos</h3>
<ol><li>Install <a href="./#install">CableToMac</a>, which is free, and connect the phone.</li><li>On the phone, choose <b>File transfer</b> in the USB notification.</li><li>Click <b>Import new</b>.</li></ol>
<p>It copies everything from the camera, sorted by month. The next time, it only brings what's new.</p>
{shot:connect-android-to-mac|An Android phone connected to a Mac, with the button to import new photos}
<h3>The rest of the files</h3>
<p>Open <b>Files</b> and drag these folders to one on your Mac, with the date in its name:</p>
<ul><li><code>Documents</code> and <code>Download</code></li><li><code>Pictures</code>, where screenshots and edited images often are</li><li><code>Music</code>, <code>Movies</code> and <code>Recordings</code>, if you have them</li><li><a href="transfer-whatsapp-photos-from-android-to-mac.html">The WhatsApp folder</a></li></ul>
<h2>Part 2: apps, messages and settings</h2>
<p>These go to your Google account, not to the Mac. Open the phone's Settings, search for <b>Backup</b> and check that it's on and when it was last made. The name and the place change with the brand. Samsung, Xiaomi and others also have a backup of their own.</p>
<p>There are three things to check one by one, because they're easy to lose:</p>
<ul><li><b>WhatsApp:</b> it has its own backup, in <b>Settings → Chats → Chat backup</b>.</li><li><b>The codes app</b> that you use to sign in to other sites. Check that it syncs, or export them.</li><li><b>Contacts:</b> make sure they're saved in your Google account and not only on the phone.</li></ul>
<h2>Check the copy</h2>
<p>A backup you haven't opened may not be one. Open a few photos from different months and a long video, and compare the number of files. Do it <b>before</b> you reset or sell the phone.</p>
<h2>Keep a second copy</h2>
<p>If your photos are only on the Mac, you still have a single copy once you delete them from the phone. Use Time Machine, or copy the folder to an external drive. In CableToMac you can also choose an external drive as the folder for photos.</p>
<h2>How often?</h2>
<p>Once a month is enough for most people. Do it also before a big trip, a system update or a visit to the repair shop.</p>
<h2>Putting it all on a new phone</h2>
<p>Sign in with the same Google account when you set up the new phone, and restore the backup. Then copy your files back with <a href="transfer-files-from-mac-to-android.html">the cable, from the Mac to Android</a>.</p>
"""),
dict(
    slug="transfer-files-from-android-to-mac", date="2027-01-01",
    title="How to Transfer Files from Android to Mac: 4 Ways",
    desc="Transfer files from Android to Mac by USB cable, cloud, Bluetooth or email: which one to choose, how long each takes, and the steps to do it by cable.",
    h1="How to transfer files from Android to Mac",
    link="How to transfer files from Android to Mac", about="By cable, cloud or Bluetooth, and when to use each.",
    body="""
<p class="lead">The fastest way is a USB cable and an app that can read Android, because Finder can't do it by itself. For one or two small files, the cloud or Bluetooth may be enough. Here are the steps for each.</p>
<h2>Which way should you choose?</h2>
<ul><li><b>Many files, videos or whole folders:</b> USB cable.</li><li><b>A document you'll also need elsewhere:</b> the cloud.</li><li><b>A small file, with no cable and no internet:</b> Bluetooth.</li><li><b>A photo or a PDF, just once:</b> email it to yourself.</li></ul>
<h2>1. With a USB cable</h2>
<p>It doesn't use the internet, it has no size limit, and it keeps the original quality.</p>
<ol><li>Install <a href="./#install">CableToMac</a>, our free app for the Mac. You don't install anything on the phone.</li><li>Connect the phone with a cable that carries data, and unlock it.</li><li>Swipe down on the phone, tap the USB notification and choose <b>File transfer</b>.</li><li>In CableToMac, open <b>Files</b>. You'll see the folders of your phone.</li><li>Select what you want and drag it to the desktop or to any folder on your Mac.</li></ol>
{shot:android-file-manager-for-mac|The files of an Android phone on a Mac, ready to drag to a folder}
<h3>Where are my files on the phone?</h3>
<ul><li><b>What you've downloaded:</b> <code>Download</code>.</li><li><b>Photos and videos from the camera:</b> <code>DCIM/Camera</code>.</li><li><b>Screenshots:</b> <code>Pictures/Screenshots</code> or <code>DCIM/Screenshots</code>, depending on the brand.</li><li><b>Documents:</b> <code>Documents</code>.</li><li><b>What you've received on WhatsApp:</b> <a href="transfer-whatsapp-photos-from-android-to-mac.html">it has its own folder</a>.</li></ul>
<h3>How long does it take?</h3>
<p>In our test, a 4.4 GB file took about two minutes from a Xiaomi Mi 10 Lite 5G, at 39 MB/s. It depends on the phone and the cable.</p>
<h2>2. Through the cloud</h2>
<ol><li>On the phone, open the file, tap <b>Share</b> and save it to your cloud storage.</li><li>On the Mac, open the same service in the browser and download it.</li></ol>
<p>It works from anywhere, and you keep a copy. For large videos it's slow, because everything goes up to the internet and comes down again, and it uses your storage space and maybe your mobile data.</p>
<h2>3. By Bluetooth</h2>
<ol><li>On the Mac, open <b>System Settings → General → Sharing</b> and turn on <b>Bluetooth Sharing</b>.</li><li>Pair the phone with the Mac in the Bluetooth settings.</li><li>On the phone, share the file and choose <b>Bluetooth</b> and then your Mac.</li></ol>
<p>It's fine for a document or a couple of photos. A long video could take hours.</p>
<h2>4. By email or chat</h2>
<p>Send it to yourself and open it on the Mac. It's quick for a PDF. Email services limit the size, often to about 25 MB, and chat apps usually reduce the quality of photos and videos unless you send them as a document.</p>
<h2>The phone doesn't show up when I connect it</h2>
<p>It's almost always one of these:</p>
<ul><li>The phone is <a href="android-only-charging-when-connected-to-mac.html">only charging</a>, and you have to choose “File transfer”.</li><li>The cable carries power but no data.</li><li>There's no app on the Mac that can read Android.</li></ul>
<p>Here's <a href="android-not-showing-up-on-mac.html">how to find out which one it is</a>.</p>
<h2>Only the photos, or the other way round?</h2>
<p>For photos there's an easier way, which copies only the new ones: see <a href="transfer-photos-from-android-to-mac.html">how to transfer photos from Android to Mac with USB</a>. To send files to the phone, see <a href="transfer-files-from-mac-to-android.html">how to transfer files from Mac to Android</a>.</p>
"""),
dict(
    slug="open-android-phone-in-finder", date="2027-01-01",
    title="How to Open Your Android Phone in Finder on a Mac",
    desc="Finder doesn't show Android phones. Here's why, and how to make yours appear in the sidebar like a USB drive, to open, copy and save files on it.",
    h1="How to open an Android phone in Finder",
    link="How to open an Android phone in Finder", about="Your phone in the sidebar, like a USB drive.",
    body="""
<p class="lead">You connect the phone and Finder shows nothing. It isn't a fault in your Mac or in the cable: Finder doesn't understand the way Android shares its files. With a small free app, the phone appears in the sidebar like any USB drive.</p>
<h2>Why doesn't Finder show Android?</h2>
<p>A USB drive gives the computer direct access to its files. Android phones don't: they stay in control and hand over the files one by one, with a protocol called MTP. Windows includes it. macOS doesn't, so it needs an app to translate.</p>
<h2>Make your phone appear in Finder</h2>
<ol><li>Install <a href="./#install">CableToMac</a> and open it. It's free and needs macOS 14 or later.</li><li>Connect the phone with a USB cable and unlock it.</li><li>On the phone, tap the USB notification and choose <b>File transfer</b>.</li><li>Open a Finder window. Your phone is in the sidebar, under <b>Locations</b>, with its own name.</li></ol>
<p>You can also click <b>Open in Finder</b> in CableToMac.</p>
{shot:connect-android-to-mac|An Android phone connected to a Mac in CableToMac, with the Open in Finder button}
<h2>What you can do from Finder</h2>
<ul><li>Open a photo or a PDF from the phone without copying it first.</li><li>Copy files in both directions, by dragging or with copy and paste.</li><li>Save directly to the phone from any app, by choosing it in the <b>Save</b> window.</li><li>Create folders, rename and delete.</li></ul>
<p>Be careful with deleting: files on the phone don't go to the Mac's Trash. They're gone for good.</p>
<h2>Finder or the app window?</h2>
<p>Use Finder for everyday files. For photos, the app is more comfortable: it shows them as a gallery sorted by month, and imports only the ones you haven't copied yet.</p>
<h2>It's not in the sidebar</h2>
<ul><li><b>Look at CableToMac first.</b> If the phone isn't there either, the problem is the connection: see <a href="android-not-showing-up-on-mac.html">how to fix it</a>.</li><li><b>Check the option.</b> In the settings of CableToMac, <b>Show the phone in Finder</b> must be on.</li><li><b>Show the section.</b> In Finder's sidebar, move the pointer over <b>Locations</b> and click the arrow if it's folded.</li></ul>
<h2>Before you unplug the cable</h2>
<p>Wait until the copies finish, and eject the phone with the button next to its name, as you would with a USB drive.</p>
<h2>Does it work with my phone?</h2>
<p>It should work with any Android that offers “File transfer”, whether it's a Samsung, a Pixel, a Xiaomi or another brand. We've tested it with two Xiaomi phones. If yours gives you trouble, <a href="https://github.com/gonzaroman/ConnectAndroidMac/issues">tell us which one it is</a>.</p>
"""),
]
