import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kquickcontrols as KQuickControls
import org.kde.kirigami as Kirigami

Kirigami.FormLayout {
    id: root
    twinFormLayouts: parentLayout
    property alias formLayout: root
    property alias cfg_Folder: folder.text
    property alias cfg_IntervalMinutes: interval.value
    property alias cfg_City: city.text
    property alias cfg_Fahrenheit: fahrenheit.checked
    property alias cfg_Use24h: use24h.checked
    property alias cfg_NumberColor: numberColor.color
    property alias cfg_SizePercent: size.value
    property alias cfg_OffsetPercent: offset.value

    QQC2.TextField {
        id: folder
        Kirigami.FormData.label: "Picture folder:"
        placeholderText: "~/Pictures/DepthClock"
        implicitWidth: Kirigami.Units.gridUnit * 18
    }
    QQC2.Label {
        text: "Prepare pictures with the depthcut tool; it writes them here."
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
        Kirigami.FormData.label: "Weather for city:"
        placeholderText: "leave empty to hide weather"
        implicitWidth: Kirigami.Units.gridUnit * 18
    }
    QQC2.CheckBox { id: fahrenheit; text: "Fahrenheit" }
    QQC2.CheckBox { id: use24h; text: "24-hour clock" }
    KQuickControls.ColorButton {
        id: numberColor
        Kirigami.FormData.label: "Date colour:"
    }
    QQC2.SpinBox {
        id: size
        Kirigami.FormData.label: "Date size (% of screen height):"
        from: 10; to: 60
    }
    QQC2.SpinBox {
        id: offset
        Kirigami.FormData.label: "Move date up/down (%):"
        from: -30; to: 30
    }
}
