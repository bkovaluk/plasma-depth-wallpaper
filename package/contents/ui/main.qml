import QtQuick
import org.kde.plasma.plasmoid

WallpaperItem {
    id: root
    Scene {
        anchors.fill: parent
        folderPath: root.configuration.Folder
        intervalMinutes: root.configuration.IntervalMinutes
        city: root.configuration.City
        motion: root.configuration.Motion
        depthPercent: root.configuration.DepthPercent
        weatherFx: root.configuration.WeatherFx
        dayNight: root.configuration.DayNight
    }
}
