// Depth wallpaper scene. depthcut gives each picture a depth map (how near every pixel is) and a
// cut-out of everything that is not sky:
//   <name>~NN.jpg        the picture
//   <name>~NN.depth.png  depth map: white = near, black = far
//   <name>~NN.fg.png     the near part only, sky transparent
// A shader slides every pixel sideways in proportion to its depth while the camera slowly orbits
// and leans toward the pointer, so near ground moves a lot, cliffs a little, sky hardly at all.
// The weather is drawn between two passes of that picture: whole picture -> lightning -> haze ->
// far fog -> far rain/snow -> near part again -> ground mist -> near rain/snow -> day/night light.
// Pure QtQuick (no Plasma imports) so tools/preview and tools/depthclock-edit can run it outside Plasma.
// Without a GPU (software rendering) the picture is shown flat.
//
// Per-picture settings live in <folder>/layouts.ini, one [group] per picture:
//   pan   which part of a too-wide picture shows: 0 = left edge, 0.5 = centre, 1 = right edge
//   fx    0 = no weather or day/night on this picture (space scenes), 1 = on (default)
import QtQuick
import QtCore
import Qt.labs.folderlistmodel

Item {
    id: scene

    property string folderPath: ""
    property int intervalMinutes: 15
    property string city: ""
    property bool motion: true        // the view sways and follows the pointer
    property int depthPercent: 100    // how far things slide: 0 = flat, 100 = normal, 200 = dramatic
    property bool weatherFx: true     // rain, snow, fog, storms from the real weather
    property bool dayNight: true      // dusk, night and dawn colour

    // editor / preview
    property bool editing: false
    property int showIndex: -1        // >= 0 pins one picture
    property int demoCode: -1         // >= 0 overrides the weather code
    property real demoHour: -1        // >= 0 overrides the time of day
    property real demoPhase: -1       // >= 0 freezes the sway at that second
    readonly property int pictureCount: pictures.length
    signal quitRequested()

    property var pictures: []
    property string currentSrc: ""
    property Item currentSlide: null
    property date now: new Date()
    property real phase: 0            // seconds of animation time

    readonly property url folderUrl: folderPath.length > 0
        ? "file://" + folderPath.replace(/^~/, StandardPaths.writableLocation(StandardPaths.HomeLocation).toString().replace("file://", ""))
        : StandardPaths.writableLocation(StandardPaths.PicturesLocation) + "/DepthClock"

    // ---------- per-picture settings ----------
    Settings { id: layouts; location: scene.folderUrl + "/layouts.ini" }
    Settings { id: autos; location: scene.folderUrl + "/auto.ini" }   // measured by depthcut
    property int layoutRev: 0
    function stemOf(src) {
        return decodeURIComponent(src.replace(/^.*\//, "")).replace(/(~\d+)?\.jpe?g$/i, "")
    }
    function num(store, stem, key, fallback) {
        layoutRev
        const v = store.value(stem + "/" + key)
        const n = Number(v)
        return v === undefined || v === null || v === "" || isNaN(n) ? fallback : n
    }
    function lay(stem, key, fallback) { return num(layouts, stem, key, fallback) }
    function setLay(stem, key, value) {
        layouts.setValue(stem + "/" + key, Math.round(value * 10000) / 10000)
        layoutRev++
    }
    function autoColor(stem, key, fallback) {
        layoutRev
        const v = autos.value(stem + "/" + key)
        return v && /^[0-9a-f]{6}$/i.test(String(v)) ? "#" + v : fallback
    }

    // ---------- weather and sun ----------
    property int liveCode: -1
    property real sunrise: 6.75       // local hours; replaced by real values once a city is set
    property real sunset: 18.25
    readonly property int code: demoCode >= 0 ? demoCode : (weatherFx ? liveCode : -1)
    readonly property real hour: demoHour >= 0 ? demoHour : now.getHours() + now.getMinutes() / 60

    readonly property real rain: code >= 95 ? 1 : code === 82 || code === 65 || code === 67 ? 1
                                 : code === 81 || code === 63 || code === 66 ? 0.7
                                 : code === 80 || code === 61 ? 0.45
                                 : code >= 51 && code <= 57 ? 0.25 : 0
    readonly property real snow: code === 75 || code === 86 ? 1 : code === 73 || code === 85 ? 0.7
                                 : code === 71 || code === 77 ? 0.4 : 0
    readonly property bool storm: code >= 95
    readonly property real fog: code === 45 || code === 48 ? 0.75 : rain > 0 || snow > 0 ? 0.3
                                : code === 3 ? 0.22 : code === 2 ? 0.1 : 0.04
    readonly property real gloom: rain > 0 ? 0.16 + 0.14 * rain : snow > 0 ? 0.1 : code === 3 || code === 45 || code === 48 ? 0.1 : 0

    function smooth(a, b, x) { const t = Math.min(1, Math.max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }
    // 0 by day, 1 at night, easing through 50 minutes of twilight
    readonly property real night: dayNight || demoHour >= 0
        ? Math.max(1 - smooth(sunrise - 0.85, sunrise, hour), smooth(sunset, sunset + 0.85, hour)) : 0
    // 1 around sunrise and sunset
    readonly property real golden: dayNight || demoHour >= 0
        ? Math.max(0, 1 - Math.min(Math.abs(hour - sunrise - 0.3), Math.abs(hour - sunset + 0.3)) / 0.9) : 0

    property var coords: null
    function getJson(url, done) {
        const x = new XMLHttpRequest()
        x.onreadystatechange = function() {
            if (x.readyState !== XMLHttpRequest.DONE || x.status !== 200) return
            try { done(JSON.parse(x.responseText)) } catch (e) { console.warn("depthclock:", e) }
        }
        x.open("GET", url)
        x.send()
    }
    function hoursOf(iso) { const m = /T(\d+):(\d+)/.exec(iso); return m ? Number(m[1]) + Number(m[2]) / 60 : -1 }
    // Open-Meteo: free, no key; it is sent only the city name, then that city's coordinates.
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
                + "&current=weather_code&daily=sunrise,sunset&forecast_days=1&timezone=auto", function(r) {
            liveCode = r.current.weather_code
            const up = hoursOf(r.daily.sunrise[0]), down = hoursOf(r.daily.sunset[0])
            if (up >= 0 && down > up) { sunrise = up; sunset = down }
        })
    }
    onCityChanged: { coords = null; liveCode = -1; refreshWeather() }
    Timer { interval: 15 * 60000; running: scene.city.trim().length > 0; repeat: true; triggeredOnStart: true; onTriggered: scene.refreshWeather() }

    // ---------- pictures ----------
    Rectangle { anchors.fill: parent; color: "#101014" }

    FolderListModel {
        id: files
        folder: scene.folderUrl
        nameFilters: ["*.jpg", "*.jpeg"]
        showDirs: false
        sortField: FolderListModel.Name
        onStatusChanged: scene.rescan()
        onCountChanged: scene.rescan()
    }
    function rescan() {
        if (files.status !== FolderListModel.Ready) return
        const list = []
        for (let i = 0; i < files.count; i++) {
            const u = files.get(i, "fileUrl").toString()
            list.push(u)
        }
        pictures = list
        pick()
    }
    // Which picture is due: derived from the clock, so every screen agrees and nothing is stored.
    function pick() {
        if (pictures.length === 0) return
        const slot = showIndex >= 0 ? showIndex : Math.floor(Date.now() / (Math.max(1, intervalMinutes) * 60000))
        const src = pictures[((slot % pictures.length) + pictures.length) % pictures.length]
        if (src === currentSrc) return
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
    // Animation clock. Slow drift needs few frames; rain and snow need more.
    Timer {
        interval: 33
        running: scene.motion && scene.demoPhase < 0 && scene.visible
        repeat: true
        onTriggered: scene.phase += interval / 1000
    }
    readonly property real t: demoPhase >= 0 ? demoPhase : phase

    // ---------- camera: a slow orbit, plus a lean toward the pointer when it is over the desktop ----------
    HoverHandler { id: pointer }
    property real leanX: motion && pointer.hovered ? pointer.point.position.x / Math.max(1, width) * 2 - 1 : 0
    property real leanY: motion && pointer.hovered ? pointer.point.position.y / Math.max(1, height) * 2 - 1 : 0
    Behavior on leanX { SmoothedAnimation { velocity: 1.6; duration: 600 } }
    Behavior on leanY { SmoothedAnimation { velocity: 1.6; duration: 600 } }
    readonly property real camX: (motion ? 0.6 * Math.sin(t * 2 * Math.PI / 16) : 0) + leanX
    readonly property real camY: (motion ? 0.3 * Math.sin(t * 2 * Math.PI / 23 + 1) : 0) + 0.6 * leanY
    readonly property bool gpu: GraphicsInfo.api !== GraphicsInfo.Software
    function rnd(i, k) { const x = Math.sin(i * 127.1 + k * 311.7) * 43758.5453; return x - Math.floor(x) }

    Item { id: slides; anchors.fill: parent }

    Text {
        anchors.centerIn: parent
        visible: files.status === FolderListModel.Ready && scene.pictures.length === 0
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
            clip: true
            property string src
            readonly property string stem: scene.stemOf(src)
            readonly property bool ready: pic.status === Image.Ready && fg.status !== Image.Loading && depth.status !== Image.Loading
            onReadyChanged: if (ready) fadeIn.start()

            readonly property bool fx: scene.lay(stem, "fx", 1) === 1
            readonly property real skyline: {     // fraction from the top, from the "~NN" in the file name
                const m = src.match(/~(\d+)\.jpe?g$/i)
                return m ? parseInt(m[1]) / 100 : 0.4
            }
            readonly property color hazeColor: scene.autoColor(stem, "haze", "#c8d2dc")
            readonly property real skyLum: scene.num(autos, stem, "sky", 0.6)

            // picture geometry: cover the screen, 8% oversize so sliding never shows an edge
            readonly property real fit: pic.implicitWidth > 0 ? Math.max(width / pic.implicitWidth, height / pic.implicitHeight) * 1.08 : 1
            readonly property real picW: pic.implicitWidth * fit
            readonly property real picH: pic.implicitHeight * fit
            readonly property real picX: -(picW - width) * scene.lay(stem, "pan", 0.5)
            readonly property real picY: -(picH - height) / 2
            // camera offset in texture units; the nearest things slide about 2.5% of the screen width each way
            readonly property point shift: Qt.point(scene.camX * 0.035 * scene.depthPercent / 100 * width / Math.max(1, picW),
                                                    scene.camY * 0.035 * scene.depthPercent / 100 * width / Math.max(1, picH))
            readonly property bool deep: scene.gpu && depth.status === Image.Ready
            readonly property real horizonY: picY + Math.max(0.2, skyline) * picH

            NumberAnimation {
                id: fadeIn
                target: slide; property: "opacity"; to: 1; duration: scene.editing ? 150 : 1200; easing.type: Easing.InOutQuad
                onFinished: {
                    if (scene.currentSlide && scene.currentSlide !== slide)
                        scene.currentSlide.destroy()
                    scene.currentSlide = slide
                }
            }

            component Precip: Item {
                // far = small, slow, faint, behind the landscape; near = big, fast, in front of it
                id: precip
                property bool far: false
                anchors.fill: parent
                visible: slide.fx && (scene.rain > 0 || scene.snow > 0)
                Repeater {
                    model: !precip.visible ? 0 : Math.round((precip.far ? 130 : 55) * Math.max(scene.rain, scene.snow))
                    Rectangle {
                        required property int index
                        readonly property int k: precip.far ? 1 : 2
                        readonly property bool flake: scene.snow > 0
                        readonly property real speed: (flake ? 0.06 : 0.9) * (precip.far ? 0.55 : 1) * (0.7 + 0.6 * scene.rnd(index, k))
                        readonly property real fall: (scene.rnd(index, k + 10) + scene.t * speed) % 1
                        readonly property real len: flake ? (precip.far ? 2.5 : 5) * (0.6 + scene.rnd(index, k + 20))
                                                          : slide.height * (precip.far ? 0.02 : 0.05) * (0.6 + 0.8 * scene.rnd(index, k + 20))
                        x: ((scene.rnd(index, k + 30) + (flake ? 0.012 * Math.sin(scene.t * 0.7 + index) : 0) + fall * 0.06) % 1) * slide.width
                        y: fall * (slide.height + len) - len
                        width: flake ? len : (precip.far ? 1 : 1.6)
                        height: len
                        radius: flake ? len / 2 : 0
                        rotation: flake ? 0 : -4
                        antialiasing: true
                        color: flake ? "#ffffff" : "#dfe8f2"
                        opacity: (flake ? 0.85 : 0.35) * (precip.far ? 0.55 : 1) * (0.5 + 0.5 * scene.rnd(index, k + 40))
                    }
                }
            }
            component FogBand: Item {
                // tiled fog texture sliding sideways
                id: band
                property real amount: 0
                property real speed: 6          // pixels per second; negative slides the other way
                readonly property real tileW: height * 1024 / 384
                width: slide.width
                visible: slide.fx && amount > 0.005
                opacity: amount
                clip: true
                Row {
                    x: -((((scene.t * band.speed) % band.tileW) + band.tileW) % band.tileW)
                    Repeater {
                        model: band.tileW > 0 ? Math.ceil(slide.width / band.tileW) + 1 : 0
                        Image { width: band.tileW; height: band.height; source: "fog.png" }
                    }
                }
            }

            component Deep: ShaderEffect {
                // one picture layer, slid per pixel by the depth map
                property var source
                property var depthMap: depth
                property point shift: slide.shift
                property real pivot: 0.3
                x: slide.picX; y: slide.picY; width: slide.picW; height: slide.picH
                visible: slide.deep
                fragmentShader: "depth.frag.qsb"
            }
            Image {
                id: depth       // white = near, black = far
                visible: false
                source: slide.src.replace(/\.jpe?g$/i, ".depth.png")
                asynchronous: true
            }

            // --- the whole picture ---
            Image {
                id: pic
                x: slide.picX; y: slide.picY; width: slide.picW; height: slide.picH
                visible: !slide.deep
                source: slide.src
                asynchronous: true
            }
            Deep { source: pic }
            // lightning lights the sky from behind, so the landscape turns to silhouette
            Rectangle {
                id: flash
                anchors.fill: parent
                color: "#eef2ff"
                opacity: 0
                SequentialAnimation {
                    id: strike
                    NumberAnimation { target: flash; property: "opacity"; to: 0.7; duration: 60 }
                    NumberAnimation { target: flash; property: "opacity"; to: 0.15; duration: 90 }
                    NumberAnimation { target: flash; property: "opacity"; to: 0.5; duration: 50 }
                    NumberAnimation { target: flash; property: "opacity"; to: 0; duration: 500 }
                }
                Timer {
                    interval: 6000 + Math.random() * 16000
                    running: scene.storm && slide.fx && scene.motion
                    repeat: true
                    onTriggered: { interval = 6000 + Math.random() * 16000; strike.restart() }
                }
            }
            // haze gathers where the sky meets the land
            Rectangle {
                x: 0; width: slide.width
                y: slide.horizonY - slide.height * 0.35; height: slide.height * 0.6
                visible: slide.fx
                opacity: Math.min(1, 0.25 + scene.fog * 1.3) * (1 - 0.5 * scene.night)
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.rgba(slide.hazeColor.r, slide.hazeColor.g, slide.hazeColor.b, 0) }
                    GradientStop { position: 0.55; color: Qt.rgba(slide.hazeColor.r, slide.hazeColor.g, slide.hazeColor.b, 0.6) }
                    GradientStop { position: 1; color: Qt.rgba(slide.hazeColor.r, slide.hazeColor.g, slide.hazeColor.b, 0) }
                }
            }
            FogBand {
                amount: scene.fog * 0.9
                speed: 5
                y: slide.horizonY - slide.height * 0.3
                height: slide.height * 0.45
            }
            Precip { far: true }

            // --- the near part again, on top of the far weather ---
            Image {
                id: fg
                x: slide.picX; y: slide.picY; width: slide.picW; height: slide.picH
                visible: !slide.deep
                source: slide.src.replace(/\.jpe?g$/i, ".fg.png")
                asynchronous: true
            }
            Deep { source: fg }
            FogBand {
                amount: Math.max(0, scene.fog - 0.15) * 0.6
                speed: -11
                y: slide.height * 0.62
                height: slide.height * 0.42
            }
            Precip { far: false }

            // --- light: overcast gloom, golden hour, night ---
            Rectangle {
                anchors.fill: parent
                visible: slide.fx
                color: "#4a5560"
                opacity: scene.gloom * (1 - scene.night)
            }
            Rectangle {
                anchors.fill: parent
                visible: slide.fx
                color: "#ff8a3c"
                opacity: 0.13 * scene.golden * Math.max(0, 1 - scene.gloom * 2)
            }
            Rectangle {
                anchors.fill: parent
                visible: slide.fx
                color: "#050a22"
                // pictures that are already dark get less
                opacity: 0.6 * scene.night * Math.min(1, Math.max(0.25, slide.skyLum / 0.6))
            }
        }
    }

    // ---------- editor ----------
    readonly property var demoWeathers: [-1, 63, 75, 45, 95, 3]
    readonly property var demoWeatherNames: ["live", "rain", "snow", "fog", "storm", "overcast"]
    readonly property var demoHours: [-1, 12, 17.9, 23]
    readonly property var demoHourNames: ["live", "noon", "dusk", "night"]
    property int demoW: 0
    property int demoH: 0
    focus: editing
    Keys.onPressed: (e) => {
        if (!editing) return
        const stem = stemOf(currentSrc), n = Math.max(1, pictures.length)
        if (e.key === Qt.Key_Right || e.key === Qt.Key_Space) showIndex = (Math.max(0, showIndex) + 1) % n
        else if (e.key === Qt.Key_Left) showIndex = (Math.max(0, showIndex) - 1 + n) % n
        else if (e.key === Qt.Key_A) setLay(stem, "pan", Math.max(0, lay(stem, "pan", 0.5) - 0.05))
        else if (e.key === Qt.Key_D) setLay(stem, "pan", Math.min(1, lay(stem, "pan", 0.5) + 0.05))
        else if (e.key === Qt.Key_X) setLay(stem, "fx", lay(stem, "fx", 1) === 1 ? 0 : 1)
        else if (e.key === Qt.Key_W) { demoW = (demoW + 1) % demoWeathers.length; demoCode = demoWeathers[demoW] }
        else if (e.key === Qt.Key_T) { demoH = (demoH + 1) % demoHours.length; demoHour = demoHours[demoH] }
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
            text: (scene.pictures.length ? (Math.max(0, scene.showIndex) + 1) + "/" + scene.pictures.length + "  " + scene.stemOf(scene.currentSrc) + "   ·   " : "")
                  + "← → picture   ·   A D pan   ·   X effects " + (scene.lay(scene.stemOf(scene.currentSrc), "fx", 1) === 1 ? "on" : "off")
                  + "   ·   W try weather: " + scene.demoWeatherNames[scene.demoW]
                  + "   ·   T try time: " + scene.demoHourNames[scene.demoH] + "   ·   Esc save & quit"
        }
    }
}
