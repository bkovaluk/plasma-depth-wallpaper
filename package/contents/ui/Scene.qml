// Depth Clock scene: wallpaper, big date number, foreground cut-out, then month/time/weather on top.
// Pure QtQuick (no Plasma imports) so tools/preview and tools/depthclock-edit can run it outside Plasma.
//
// Per-picture layout lives in <folder>/layouts.ini, one [group] per picture:
//   cx, cy   centre / baseline of the date number, as fractions of the screen
//   size     height of the number, as a fraction of screen height
//   wx, wy   centre of the weather row, as fractions of the screen
//   wsize    weather row scale (1 = default)
//   light    date colours: unset = measured from the picture, 1 = pale, 0 = dark
//   wlight   weather colour: unset = same as the date text, 1 = pale, 0 = dark
//   front    1 = draw the date in front of the landscape (no depth effect)
//   pan      which part of a too-wide picture shows: 0 = left edge, 0.5 = centre, 1 = right edge
// depthclock-edit writes that file; the wallpaper re-reads it every few seconds.
import QtQuick
import QtCore
import Qt.labs.folderlistmodel

Item {
    id: scene

    property string folderPath: ""
    property int intervalMinutes: 30
    property string city: ""
    property bool fahrenheit: true
    property bool use24h: false
    property color numberColor: "#1c1a26"
    property int sizePercent: 30
    property int offsetPercent: 0

    // { temp, low, code, isDay } or null. Set from outside only by the preview/edit tools.
    property var weather: null
    property date now: new Date()
    property string currentSrc: ""
    property Item currentSlide: null

    // editor support
    property bool editing: false
    property int showIndex: -1   // >= 0 pins one picture (editor, preview)
    readonly property int pictureCount: files.count
    signal quitRequested()

    readonly property url folderUrl: folderPath.length > 0
        ? "file://" + folderPath.replace(/^~/, StandardPaths.writableLocation(StandardPaths.HomeLocation).toString().replace("file://", ""))
        : StandardPaths.writableLocation(StandardPaths.PicturesLocation) + "/DepthClock"

    // ---------- per-picture layout ----------
    Settings {
        id: layouts
        location: scene.folderUrl + "/layouts.ini"
    }
    // colours measured from each picture by depthcut
    Settings {
        id: autos
        location: scene.folderUrl + "/auto.ini"
    }
    function autoColor(stem, key, fallback) {
        layoutRev
        const v = autos.value(stem + "/" + key)
        return v && /^[0-9a-f]{6}$/i.test(String(v)) ? "#" + v : fallback
    }
    property int layoutRev: 0
    function stemOf(src) {
        return decodeURIComponent(src.replace(/^.*\//, "")).replace(/(~\d+)?\.jpe?g$/i, "")
    }
    function lay(stem, key, fallback) {
        layoutRev  // re-evaluate bindings when the file changes
        const v = layouts.value(stem + "/" + key)
        const n = Number(v)
        return v === undefined || v === null || v === "" || isNaN(n) ? fallback : n
    }
    function setLay(stem, key, value) {
        layouts.setValue(stem + "/" + key, Math.round(value * 10000) / 10000)
        layoutRev++
    }
    function resetLay(stem) {
        for (const k of ["cx", "cy", "size", "wx", "wy", "wsize", "light", "pan", "wlight", "front"])
            layouts.setValue(stem + "/" + k, "")
        layoutRev++
    }

    Rectangle { anchors.fill: parent; color: "#101014" }

    FolderListModel {
        id: files
        folder: scene.folderUrl
        nameFilters: ["*.jpg", "*.jpeg"]
        showDirs: false
        sortField: FolderListModel.Name
        onStatusChanged: scene.pick()
        onCountChanged: scene.pick()
    }

    // Which picture is due: derived from the clock, so every screen agrees and nothing is stored.
    function pick() {
        if (files.status !== FolderListModel.Ready || files.count === 0)
            return
        const slot = showIndex >= 0 ? showIndex : Math.floor(Date.now() / (Math.max(1, intervalMinutes) * 60000))
        const src = files.get(((slot % files.count) + files.count) % files.count, "fileUrl").toString()
        if (src === currentSrc)
            return
        currentSrc = src
        slideComp.createObject(slides, { src: src })
    }
    onIntervalMinutesChanged: pick()
    onShowIndexChanged: pick()

    Timer {
        interval: 5000; running: true; repeat: true
        onTriggered: {
            scene.now = new Date()
            scene.pick()
            if (!scene.editing) { layouts.sync(); autos.sync(); scene.layoutRev++ }
        }
    }

    Item { id: slides; anchors.fill: parent }

    Text {
        anchors.centerIn: parent
        visible: files.status === FolderListModel.Ready && files.count === 0
        color: "#b0b0c0"
        font.pixelSize: scene.height * 0.022
        horizontalAlignment: Text.AlignHCenter
        text: "No pictures in " + scene.folderUrl.toString().replace("file://", "") + "\nPrepare some with:  depthcut picture.jpg"
    }

    Component {
        id: slideComp
        Item {
            id: slide
            anchors.fill: parent
            opacity: 0
            property string src
            readonly property string stem: scene.stemOf(src)
            readonly property bool ready: bg.status === Image.Ready && fg.status !== Image.Loading
            onReadyChanged: if (ready) fadeIn.start()

            // skyline, as a fraction from the top of the picture, from the "~NN" in the file name
            readonly property real sky: {
                const m = src.match(/~(\d+)\.jpe?g$/i)
                return m ? Math.min(75, Math.max(25, parseInt(m[1]))) / 100 : 0.5
            }
            readonly property real fit: bg.implicitWidth > 0 ? Math.max(width / bg.implicitWidth, height / bg.implicitHeight) : 1
            readonly property real skyY: (height - bg.implicitHeight * fit) / 2 + sky * bg.implicitHeight * fit
            readonly property real picW: bg.implicitWidth * fit
            readonly property real picH: bg.implicitHeight * fit
            readonly property real picX: -(picW - width) * scene.lay(stem, "pan", 0.5)
            readonly property real picY: -(picH - height) / 2

            // layout: saved values, else defaults hung on the skyline
            readonly property real px: height * scene.lay(stem, "size", scene.sizePercent / 100)
            readonly property real autoBaseY: Math.min(height * 0.8, Math.max(px * 0.8, skyY + px * 0.16 + height * scene.offsetPercent / 100))
            readonly property real baseY: height * scene.lay(stem, "cy", autoBaseY / Math.max(1, height))
            readonly property real centerX: width * scene.lay(stem, "cx", 0.5)
            readonly property real wScale: scene.lay(stem, "wsize", 1)
            readonly property real weatherX: width * scene.lay(stem, "wx", centerX / Math.max(1, width))
            readonly property real weatherY: height * scene.lay(stem, "wy", (baseY + px * 0.27) / Math.max(1, height))
            // colours: measured from the picture unless overridden (light: 1 pale / 0 dark)
            readonly property int lightMode: scene.lay(stem, "light", -1)
            readonly property color digitColor: lightMode === 1 ? "#ece8df" : lightMode === 0 ? scene.numberColor
                                                : scene.autoColor(stem, "tone", scene.numberColor)
            readonly property color ink: lightMode === 1 ? "#f4f1ea" : lightMode === 0 ? "#f4f1ea"
                                         : scene.autoColor(stem, "ink", "#f4f1ea")
            readonly property int wlightMode: scene.lay(stem, "wlight", -1)
            readonly property color weatherInk: wlightMode === 1 ? "#f4f1ea" : wlightMode === 0 ? "#14161c" : ink
            readonly property bool front: scene.lay(stem, "front", 0) === 1
            function halo(c) { return (0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b) > 0.5 ? "#40101018" : "#40ffffff" }

            NumberAnimation {
                id: fadeIn
                target: slide; property: "opacity"; to: 1; duration: scene.editing ? 150 : 900; easing.type: Easing.InOutQuad
                onFinished: {
                    if (scene.currentSlide && scene.currentSlide !== slide)
                        scene.currentSlide.destroy()
                    scene.currentSlide = slide
                }
            }

            component Digits: Text {
                text: Qt.formatDate(scene.now, "d")
                font.family: "Inter Display"
                font.weight: Font.Black
                font.pixelSize: slide.px
                font.letterSpacing: -slide.px * 0.03
            }

            Image {
                id: bg
                x: slide.picX; y: slide.picY; width: slide.picW; height: slide.picH
                source: slide.src
                asynchronous: true
            }

            // --- behind the landscape: the day of the month ---
            Item {
                id: number
                z: slide.front ? 1 : 0
                width: numText.width
                height: numText.height
                x: slide.centerX - width / 2
                y: slide.baseY - numText.baselineOffset
                Digits { id: numText; visible: false }
                // top-to-bottom fade built from clipped bands: no shader, so it also works
                // with the software renderer
                Repeater {
                    model: 32
                    Item {
                        required property int index
                        y: Math.round(index * number.height / 32)
                        width: number.width
                        height: Math.round((index + 1) * number.height / 32) - y
                        clip: true
                        opacity: 0.92 - 0.5 * index / 31
                        Digits { y: -parent.y; color: slide.digitColor }
                    }
                }
            }

            // --- the landscape cut-out, covering the bottom of the number ---
            Image {
                id: fg
                z: 0
                x: slide.picX; y: slide.picY; width: slide.picW; height: slide.picH
                source: slide.src.replace(/\.jpe?g$/i, ".fg.png")
                asynchronous: true
            }

            // --- in front of everything: weekday, month, time, weather ---
            Text {
                id: weekday
                z: 2
                text: Qt.formatDate(scene.now, "dddd").toUpperCase()
                color: slide.ink
                style: Text.Outline; styleColor: slide.halo(color)
                opacity: 0.9
                font.family: "Inter"
                font.weight: Font.Light
                font.pixelSize: slide.px * 0.055
                font.letterSpacing: slide.px * 0.03
                rotation: -90
                transformOrigin: Item.Center
                x: number.x - slide.px * 0.08 - width / 2
                y: slide.baseY - slide.px * 0.36 - height / 2
            }
            Column {
                id: monthBlock
                z: 2
                x: number.x + number.width * 0.26
                y: slide.baseY - slide.px * 0.52
                spacing: slide.px * 0.03
                Text {
                    text: Qt.formatDate(scene.now, "MMMM").toUpperCase()
                    color: slide.ink
                    style: Text.Outline; styleColor: slide.halo(color)
                    font.family: "Inter Display"
                    font.weight: Font.Light
                    font.pixelSize: slide.px * 0.2
                    font.letterSpacing: slide.px * 0.004
                }
                Text {
                    id: timeText
                    text: Qt.formatTime(scene.now, scene.use24h ? "HH:mm" : "h:mm AP")
                    color: slide.ink
                    style: Text.Outline; styleColor: slide.halo(color)
                    font.family: "Inter"
                    font.weight: Font.Light
                    font.pixelSize: slide.px * 0.075
                }
                Rectangle { width: timeText.width; height: Math.max(1, slide.px * 0.008); color: slide.ink }
            }
            Row {
                id: weatherRow
                z: 2
                readonly property real u: slide.height * 0.3 * slide.wScale
                visible: scene.weather !== null
                x: slide.weatherX - width / 2
                y: slide.weatherY - height / 2
                spacing: u * 0.22
                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    width: weatherRow.u * 0.2; height: width
                    sourceSize: Qt.size(width, height)
                    source: scene.weather ? scene.iconUrl(scene.iconFor(scene.weather.code, scene.weather.isDay), slide.weatherInk) : ""
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: scene.weather ? Math.round(scene.weather.temp) + "°" : ""
                    color: slide.weatherInk
                    style: Text.Outline; styleColor: slide.halo(color)
                    font.family: "Inter Display"
                    font.weight: Font.Medium
                    font.pixelSize: weatherRow.u * 0.2
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: weatherRow.u * 0.015
                    Text {
                        text: scene.weather ? scene.labelFor(scene.weather.code) : ""
                        color: slide.weatherInk
                        style: Text.Outline; styleColor: slide.halo(color)
                        font.family: "Inter"; font.weight: Font.Medium
                        font.pixelSize: weatherRow.u * 0.075
                    }
                    Text {
                        text: scene.weather ? "Low tonight " + Math.round(scene.weather.low) + "°" : ""
                        color: slide.weatherInk; opacity: 0.9
                        style: Text.Outline; styleColor: slide.halo(color)
                        font.family: "Inter"; font.weight: Font.Light
                        font.pixelSize: weatherRow.u * 0.05
                    }
                }
            }

            // --- editor handles: drag to move, wheel to resize ---
            component Handle: MouseArea {
                id: handle
                z: 3
                property string keyX
                property string keyY
                property string keySize
                property real valX
                property real valY
                property real valSize
                property real minSize: 0.08
                property real maxSize: 0.7
                property real startX; property real startY; property real fromX; property real fromY
                visible: scene.editing
                cursorShape: Qt.SizeAllCursor
                hoverEnabled: true
                onPressed: (m) => {
                    const p = mapToItem(slide, m.x, m.y)
                    startX = p.x; startY = p.y; fromX = valX; fromY = valY
                }
                onPositionChanged: (m) => {
                    if (!pressed) return
                    const p = mapToItem(slide, m.x, m.y)
                    scene.setLay(slide.stem, keyX, Math.min(1, Math.max(0, fromX + (p.x - startX) / slide.width)))
                    scene.setLay(slide.stem, keyY, Math.min(1, Math.max(0, fromY + (p.y - startY) / slide.height)))
                }
                onWheel: (w) => scene.setLay(slide.stem, keySize,
                    Math.min(maxSize, Math.max(minSize, valSize * (w.angleDelta.y > 0 ? 1.05 : 1 / 1.05))))
                Rectangle {
                    anchors.fill: parent
                    color: "transparent"
                    border.color: handle.containsMouse || handle.pressed ? "#ffffff" : "#80ffffff"
                    border.width: 1
                    radius: 6
                }
            }
            Handle {
                x: weekday.x + weekday.width / 2 - weekday.height
                y: number.y + number.height * 0.12
                width: Math.max(number.x + number.width, monthBlock.x + monthBlock.width) - x + 8
                height: number.height * 0.78
                keyX: "cx"; keyY: "cy"; keySize: "size"
                valX: slide.centerX / slide.width; valY: slide.baseY / slide.height; valSize: slide.px / slide.height
            }
            Handle {
                x: weatherRow.x - 10; y: weatherRow.y - 8
                width: weatherRow.width + 20; height: weatherRow.height + 16
                keyX: "wx"; keyY: "wy"; keySize: "wsize"
                valX: slide.weatherX / slide.width; valY: slide.weatherY / slide.height; valSize: slide.wScale
                minSize: 0.4; maxSize: 3
            }
        }
    }

    // ---------- editor chrome ----------
    focus: editing
    Keys.onPressed: (e) => {
        if (!editing) return
        const stem = stemOf(currentSrc)
        if (e.key === Qt.Key_Right || e.key === Qt.Key_Space) showIndex = (Math.max(0, showIndex) + 1) % Math.max(1, files.count)
        else if (e.key === Qt.Key_Left) showIndex = (Math.max(0, showIndex) - 1 + files.count) % Math.max(1, files.count)
        else if (e.key === Qt.Key_A) setLay(stem, "pan", Math.max(0, lay(stem, "pan", 0.5) - 0.05))
        else if (e.key === Qt.Key_D) setLay(stem, "pan", Math.min(1, lay(stem, "pan", 0.5) + 0.05))
        else if (e.key === Qt.Key_L) setLay(stem, "light", (lay(stem, "light", -1) + 2) % 3 - 1)
        else if (e.key === Qt.Key_W) setLay(stem, "wlight", (lay(stem, "wlight", -1) + 2) % 3 - 1)
        else if (e.key === Qt.Key_F) setLay(stem, "front", lay(stem, "front", 0) === 1 ? 0 : 1)
        else if (e.key === Qt.Key_R) resetLay(stem)
        else if (e.key === Qt.Key_Escape || e.key === Qt.Key_Q) { layouts.sync(); quitRequested() }
    }
    Rectangle {
        visible: scene.editing
        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter; bottomMargin: 24 }
        width: hint.width + 36; height: hint.height + 20
        radius: height / 2
        color: "#c0101014"
        Text {
            id: hint
            anchors.centerIn: parent
            color: "white"
            font.family: "Inter"
            font.pixelSize: 15
            text: (files.count ? (Math.max(0, scene.showIndex) + 1) + "/" + files.count + "  " + scene.stemOf(scene.currentSrc) + "   ·   " : "")
                  + "drag to move   ·   scroll to resize   ·   ← → picture   ·   A D pan picture   ·   L date colour   ·   W weather colour   ·   F date in front   ·   R reset   ·   Esc save & quit"
        }
    }

    // ---------- weather (Open-Meteo: free, no key; sends only the city name / its coordinates) ----------
    property var coords: null
    // weather glyphs, drawn in whatever ink colour the picture calls for
    readonly property var glyphs: ({
        sun: '<circle cx="24" cy="24" r="9" fill="INK"/><path d="M24 5v5M24 38v5M5 24h5M38 24h5M10.6 10.6l3.5 3.5M33.9 33.9l3.5 3.5M10.6 37.4l3.5-3.5M33.9 14.1l3.5-3.5"/>',
        moon: '<path d="M36 28A14 14 0 1 1 20 12a11 11 0 0 0 16 16z" fill="INK"/>',
        cloud: '<path d="M14 34h21a8 8 0 0 0 1-15.9A11 11 0 0 0 15 20a7 7 0 0 0-1 14z" fill="INK"/>',
        partly: '<circle cx="17" cy="15" r="6" fill="INK"/><path d="M17 3v3M5 15h3M8.5 6.5l2 2M25.5 6.5l-2 2"/><path d="M16 38h19a7 7 0 0 0 1-13.9A10 10 0 0 0 17 26a6 6 0 0 0-1 12z" fill="INK"/>',
        rain: '<path d="M14 28h21a8 8 0 0 0 1-15.9A11 11 0 0 0 15 14a7 7 0 0 0-1 14z" fill="INK"/><path d="M16 34l-2 7M24 34l-2 7M32 34l-2 7"/>',
        snow: '<path d="M14 28h21a8 8 0 0 0 1-15.9A11 11 0 0 0 15 14a7 7 0 0 0-1 14z" fill="INK"/><path d="M15 36v.1M24 36v.1M33 36v.1M19.5 42v.1M28.5 42v.1" stroke-width="4"/>',
        storm: '<path d="M14 28h21a8 8 0 0 0 1-15.9A11 11 0 0 0 15 14a7 7 0 0 0-1 14z" fill="INK"/><path d="M26 31l-5 7h6l-4 7"/>',
        fog: '<path d="M14 24h21a8 8 0 0 0 1-15.9A11 11 0 0 0 15 10a7 7 0 0 0-1 14z" fill="INK"/><path d="M8 31h32M12 37h24M17 43h14"/>'
    })
    function iconUrl(name, ink) {
        const c = "rgb(" + Math.round(ink.r * 255) + "," + Math.round(ink.g * 255) + "," + Math.round(ink.b * 255) + ")"
        const svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" fill="none" stroke="' + c
                  + '" stroke-width="3" stroke-linecap="round" stroke-linejoin="round">' + glyphs[name].replace(/INK/g, c) + '</svg>'
        return "data:image/svg+xml;utf8," + encodeURIComponent(svg)
    }
    function iconFor(code, isDay) {
        if (code === 0 || code === 1) return isDay ? "sun" : "moon"
        if (code === 2) return isDay ? "partly" : "cloud"
        if (code === 3) return "cloud"
        if (code === 45 || code === 48) return "fog"
        if ((code >= 71 && code <= 77) || code === 85 || code === 86) return "snow"
        if (code >= 95) return "storm"
        return "rain"
    }
    function labelFor(code) {
        const names = { 0: "Clear", 1: "Mostly clear", 2: "Partly cloudy", 3: "Overcast", 45: "Fog", 48: "Freezing fog" }
        if (names[code] !== undefined) return names[code]
        if (code >= 51 && code <= 57) return "Drizzle"
        if (code >= 61 && code <= 67) return "Rain"
        if (code >= 71 && code <= 77) return "Snow"
        if (code >= 80 && code <= 82) return "Showers"
        if (code === 85 || code === 86) return "Snow showers"
        if (code >= 95) return "Thunderstorm"
        return ""
    }
    function getJson(url, done) {
        const x = new XMLHttpRequest()
        x.onreadystatechange = function() {
            if (x.readyState !== XMLHttpRequest.DONE || x.status !== 200) return
            try { done(JSON.parse(x.responseText)) } catch (e) { console.warn("depthclock:", e) }
        }
        x.open("GET", url)
        x.send()
    }
    function refreshWeather() {
        if (city.trim().length === 0) return
        if (!coords) {
            getJson("https://geocoding-api.open-meteo.com/v1/search?count=1&name=" + encodeURIComponent(city.trim()), function(r) {
                if (r.results && r.results.length) {
                    coords = { lat: r.results[0].latitude, lon: r.results[0].longitude }
                    refreshWeather()
                }
            })
            return
        }
        getJson("https://api.open-meteo.com/v1/forecast?latitude=" + coords.lat + "&longitude=" + coords.lon
                + "&current=temperature_2m,weather_code,is_day&daily=temperature_2m_min&forecast_days=1&timezone=auto"
                + "&temperature_unit=" + (fahrenheit ? "fahrenheit" : "celsius"), function(r) {
            weather = { temp: r.current.temperature_2m, code: r.current.weather_code,
                        isDay: r.current.is_day === 1, low: r.daily.temperature_2m_min[0] }
        })
    }
    onCityChanged: { coords = null; if (city.trim().length === 0) weather = null; else refreshWeather() }
    onFahrenheitChanged: refreshWeather()
    Timer { interval: 15 * 60000; running: scene.city.trim().length > 0; repeat: true; triggeredOnStart: true; onTriggered: scene.refreshWeather() }
}
