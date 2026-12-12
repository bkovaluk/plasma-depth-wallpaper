import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

Kirigami.FormLayout {
    id: root
    twinFormLayouts: parentLayout
    property alias formLayout: root
    property alias cfg_Folder: folder.text
    property alias cfg_IntervalMinutes: interval.value
    property alias cfg_City: city.text
    property alias cfg_Motion: motion.checked
    property alias cfg_DepthPercent: depthPercent.value
    property alias cfg_WeatherFx: weatherFx.checked
    property alias cfg_DayNight: dayNight.checked

    QQC2.TextField {
        id: folder
        Kirigami.FormData.label: "Picture folder:"
        placeholderText: "~/Pictures/DepthClock"
        implicitWidth: Kirigami.Units.gridUnit * 18
    }
    QQC2.Label {
        text: "Add pictures with depthclock-add; tune them with depthclock-edit."
        font: Kirigami.Theme.smallFont
        opacity: 0.7
    }
    QQC2.SpinBox {
        id: interval
        Kirigami.FormData.label: "Change every (minutes):"
        from: 1; to: 1440
    }
    QQC2.TextField {
        id: city
        Kirigami.FormData.label: "City (weather and sun times):"
        placeholderText: "leave empty for no weather"
        implicitWidth: Kirigami.Units.gridUnit * 18
    }
    QQC2.Slider {
        id: depthPercent
        Kirigami.FormData.label: "Depth strength:"
        from: 0; to: 150; stepSize: 10
        implicitWidth: Kirigami.Units.gridUnit * 12
    }
    QQC2.CheckBox { id: motion; Kirigami.FormData.label: "Effects:"; text: "View sways and follows the pointer" }
    QQC2.CheckBox { id: weatherFx; text: "Rain, snow, fog and storms from the real weather" }
    QQC2.CheckBox { id: dayNight; text: "Dusk, night and dawn light" }
}
