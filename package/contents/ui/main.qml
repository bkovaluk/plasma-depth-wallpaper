import QtQuick
import org.kde.plasma.plasmoid

WallpaperItem {
    id: root
    Scene {
        anchors.fill: parent
        folderPath: root.configuration.Folder
        intervalMinutes: root.configuration.IntervalMinutes
        city: root.configuration.City
        fahrenheit: root.configuration.Fahrenheit
        use24h: root.configuration.Use24h
        numberColor: root.configuration.NumberColor
        sizePercent: root.configuration.SizePercent
        offsetPercent: root.configuration.OffsetPercent
    }
}
