// Help content in English and German. Sections marked data-only="app" show only in the Mac app.
// SETUP is the lamp setup per connection, shown by the ⓘ next to the Wi-Fi/USB-DMX switch and in the help page.

const SETUP = {
  en: {
    wifi: `
<h2>Setup for Wi-Fi</h2>
<p>The app talks to one lamp, the master, over its own Wi-Fi. The master passes everything on to the other lamps over wireless DMX. The lamp keys are <b>MENU</b>, <b>UP</b>, <b>DOWN</b> and <b>ENTER</b>.</p>
<ol>
  <li>Charge the lamps and switch them on.</li>
  <li><b>Master:</b> press MENU until <code>WIFI</code> shows, then ENTER. The display then shows <code>LED-xxx</code>, the name of its Wi-Fi.</li>
  <li><b>Other lamps:</b> put them into sync/slave mode. If one doesn't follow, set <code>2.4G</code> to <code>ON</code> in its menu and in the master's.</li>
  <li><b>Computer:</b> join the Wi-Fi <code>LED-xxx</code>. If it's also on a cable, internet keeps working.</li>
  <li><b>App:</b> choose “Wi-Fi” at the top left. A green dot and “connected” show the link works. If not, tap “Reconnect”.</li>
</ol>`,
    dmx: `
<h2>Setup for USB-DMX</h2>
<p>A USB-DMX cable (FTDI, “Open DMX”) connects the computer to the master. The master passes everything on to the other lamps over wireless DMX, and the computer stays on its normal network. The lamp keys are <b>MENU</b>, <b>UP</b>, <b>DOWN</b> and <b>ENTER</b>.</p>
<ol>
  <li>Plug the cable into the computer and into the master's DMX input.</li>
  <li><b>Address:</b> on the master, press MENU until <code>A001</code> shows, then ENTER. Pick <code>A001</code> with UP/DOWN and confirm with ENTER. On the remote, the <b>0</b> key does the same.</li>
  <li><b>Channel mode:</b> press MENU until <code>Chnd</code> shows, then ENTER. Pick <code>10CH</code> with UP/DOWN and confirm with ENTER.</li>
  <li><b>Optional:</b> under <code>FAIL</code>, choose <code>HOLd</code>. The lamps then keep their light when the app quits. With <code>BLnd</code> they go dark.</li>
  <li><b>Other lamps:</b> leave them in sync/slave mode. If one doesn't follow, set <code>2.4G</code> to <code>ON</code> in its menu and in the master's.</li>
  <li><b>App:</b> choose “USB-DMX” at the top left. A green dot and “connected” mean the cable was found.</li>
</ol>
<p>Over DMX the app draws the effects itself, so they look slightly different than over Wi-Fi.</p>`,
  },
  de: {
    wifi: `
<h2>Einrichtung für WLAN</h2>
<p>Die App spricht mit einer Lampe, dem Master, über dessen eigenes WLAN. Der Master gibt alles per Funk-DMX an die übrigen Lampen weiter. Die Tasten an der Lampe heißen <b>MENU</b>, <b>UP</b>, <b>DOWN</b> und <b>ENTER</b>.</p>
<ol>
  <li>Lampen laden und einschalten.</li>
  <li><b>Master:</b> MENU drücken, bis <code>WIFI</code> erscheint, dann ENTER. Das Display zeigt danach <code>LED-xxx</code>, den Namen seines WLANs.</li>
  <li><b>Übrige Lampen:</b> in den Sync-/Slave-Modus stellen. Folgt eine nicht, in ihrem Menü und beim Master <code>2.4G</code> auf <code>ON</code> stellen.</li>
  <li><b>Rechner:</b> mit dem WLAN <code>LED-xxx</code> verbinden. Hängt er zusätzlich am Kabel, läuft das Internet weiter.</li>
  <li><b>App:</b> oben links „WLAN“ wählen. Ein grüner Punkt und „verbunden“ zeigen, dass es klappt. Falls nicht, auf „Neu verbinden“ tippen.</li>
</ol>`,
    dmx: `
<h2>Einrichtung für USB-DMX</h2>
<p>Ein USB-DMX-Kabel (FTDI, „Open DMX“) verbindet den Rechner mit dem Master. Der Master gibt alles per Funk-DMX an die übrigen Lampen weiter, und der Rechner bleibt in seinem normalen Netz. Die Tasten an der Lampe heißen <b>MENU</b>, <b>UP</b>, <b>DOWN</b> und <b>ENTER</b>.</p>
<ol>
  <li>Kabel an den Rechner und an den DMX-Eingang des Masters stecken.</li>
  <li><b>Adresse:</b> am Master MENU drücken, bis <code>A001</code> erscheint, dann ENTER. Mit UP/DOWN <code>A001</code> wählen und mit ENTER bestätigen. Auf der Fernbedienung erledigt das die Taste <b>0</b>.</li>
  <li><b>Kanalmodus:</b> MENU drücken, bis <code>Chnd</code> erscheint, dann ENTER. Mit UP/DOWN <code>10CH</code> wählen und mit ENTER bestätigen.</li>
  <li><b>Optional:</b> unter <code>FAIL</code> den Wert <code>HOLd</code> wählen. Dann behalten die Lampen ihr Licht, wenn die App beendet wird. Mit <code>BLnd</code> werden sie dunkel.</li>
  <li><b>Übrige Lampen:</b> im Sync-/Slave-Modus lassen. Folgt eine nicht, in ihrem Menü und beim Master <code>2.4G</code> auf <code>ON</code> stellen.</li>
  <li><b>App:</b> oben links „USB-DMX“ wählen. Ein grüner Punkt und „verbunden“ heißen, dass das Kabel gefunden wurde.</li>
</ol>
<p>Über DMX zeichnet die App die Effekte selbst, deshalb sehen sie etwas anders aus als über WLAN.</p>`,
  },
};

const HELP = {
  en: `
<h2>What it does</h2>
<p>DnD-Ambient-Control sets the mood at the table. It controls the Oloaxolx ZQ01248EU par lights over Wi-Fi or a USB-DMX cable and plays a matching soundscape. A scene combines both: one tap gives you the tavern, the dungeon or the boss fight.</p>

${SETUP.en.wifi}
${SETUP.en.dmx}

<h2>Using it</h2>
<ul>
  <li><b>Scenes</b> set light and sound together. Tap one to start it.</li>
  <li><b>Color, White, Effects</b> control the light directly. Effects are the lamp's built-in programs, and Speed sets their tempo.</li>
  <li><b>Ambience</b> holds animations the app plays itself, such as fireplace, thunderstorm or heartbeat. They run only while the app stays open.</li>
  <li><b>Your own scenes</b>: set up the light, then tap “+ Save current”. To delete one, tap “Edit”, then the ×.</li>
  <li>Switching scenes dims briefly and fades back up. <b>Blackout</b> turns the lamps dark at once while the sound plays on. The next scene then fades in slowly, which works well for a big reveal.</li>
  <li><b>Moments</b> such as healing or a natural 20 flash light and sound for a second or two. Afterwards, the scene carries on. <b>Spells</b> work the same way, grouped by element, with one or more for every damage type: lightning bolt, fireball, ice storm, poison spray and more.</li>
  <li><b>Countdown</b> builds time pressure. The light glows redder and pulses faster towards zero while a clock ticks, then it bursts. A scene change cancels it, moments don't.</li>
  <li>The slider next to “Sound” sets the volume, and ▶︎/❚❚ next to it pauses and resumes the sound. The speaker button mutes it, and the power button switches the lamps on and off.</li>
</ul>

<section data-only="app">
<h2>Spotify</h2>
<p>Any scene can play a Spotify playlist instead of its synthesized sound, for example a tavern playlist with lutes and chatter. You need the Spotify desktop app on this Mac.</p>
<ol>
  <li>In Spotify, open a playlist, then choose Share → Copy link.</li>
  <li>Here, tap “Edit”, then the ♫ on a scene, and paste the link. An empty field returns the scene to its synthesized sound.</li>
  <li>On first use, macOS asks whether this app may control Spotify. Allow it. If you declined, turn it on under System Settings → Privacy &amp; Security → Automation.</li>
</ol>
<p>The lamp Wi-Fi has no internet. Download the playlists in Spotify beforehand, and they play offline. The volume slider and the mute button control Spotify too.</p>
</section>
`,
  de: `
<h2>Was die App macht</h2>
<p>DnD-Ambient-Control sorgt für Stimmung am Spieltisch. Die App steuert die Par-Lights Oloaxolx ZQ01248EU per WLAN oder USB-DMX-Kabel und spielt eine passende Geräuschkulisse. Eine Szene verbindet beides: Ein Tipp, und ihr sitzt in der Taverne, im Dungeon oder im Bosskampf.</p>

${SETUP.de.wifi}
${SETUP.de.dmx}

<h2>Bedienung</h2>
<ul>
  <li><b>Szenen</b> stellen Licht und Sound gemeinsam ein. Ein Tipp startet sie.</li>
  <li><b>Farbe, Weiß, Effekte</b> steuern das Licht direkt. Effekte sind die eingebauten Programme der Lampe, Tempo regelt ihre Geschwindigkeit.</li>
  <li><b>Atmo</b> enthält Animationen, die die App selbst abspielt, etwa Kaminfeuer, Gewitter oder Herzschlag. Sie laufen nur, solange die App offen bleibt.</li>
  <li><b>Eigene Szenen</b>: Licht einstellen, dann „+ Aktuelles speichern“. Zum Löschen auf „Bearbeiten“ und dann auf das × tippen.</li>
  <li>Beim Szenenwechsel dimmt das Licht kurz ab und blendet wieder auf. <b>Blackout</b> macht die Lampen sofort dunkel, der Sound läuft weiter. Die nächste Szene blendet dann langsam auf, gut für eine große Enthüllung.</li>
  <li><b>Momente</b> wie Heilung oder eine natürliche 20 lassen Licht und Klang ein, zwei Sekunden aufblitzen. Danach läuft die Szene weiter. <b>Zauber</b> funktionieren genauso, nach Element gruppiert, mit mindestens einem für jeden Schadenstyp: Blitz, Feuerball, Eissturm, Giftspritzer und mehr.</li>
  <li><b>Countdown</b> sorgt für Zeitdruck. Das Licht glüht bis null immer röter und pulsiert schneller, dazu tickt eine Uhr, am Ende knallt es. Ein Szenenwechsel bricht ihn ab, Momente nicht.</li>
  <li>Der Regler neben „Sound“ stellt die Lautstärke ein, ▶︎/❚❚ daneben pausiert den Sound und setzt ihn fort. Die Lautsprecher-Taste schaltet ihn stumm, die Power-Taste schaltet die Lampen an und aus.</li>
</ul>

<section data-only="app">
<h2>Spotify</h2>
<p>Jede Szene kann statt des Synthi-Sounds eine Spotify-Playlist spielen, zum Beispiel eine Tavernen-Playlist mit Laute und Stimmengewirr. Dafür muss die Spotify-App auf diesem Mac installiert sein.</p>
<ol>
  <li>In Spotify eine Playlist öffnen, dann Teilen → Link kopieren.</li>
  <li>Hier auf „Bearbeiten“ tippen, dann auf das ♫ einer Szene, und den Link einfügen. Ein leeres Feld schaltet die Szene zurück auf den Synthi-Sound.</li>
  <li>Beim ersten Mal fragt macOS, ob diese App Spotify steuern darf. Erlauben. Falls abgelehnt: Systemeinstellungen → Datenschutz &amp; Sicherheit → Automation.</li>
</ol>
<p>Das Lampen-WLAN hat kein Internet. Playlists vorher in Spotify herunterladen, dann laufen sie offline. Lautstärkeregler und Stummschalter gelten auch für Spotify.</p>
</section>
`,
};
