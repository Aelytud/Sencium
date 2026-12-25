// The models behind KDE's own start menu: the same favourites, categories,
// places and search results
pragma Singleton
import QtQuick
import Quickshell
import org.kde.plasma.private.kicker as Kicker

Singleton {
    id: root
    readonly property alias menu: menu
    readonly property alias favorites: menu.favoritesModel
    readonly property alias computer: computer
    readonly property alias files: files
    readonly property alias runner: runner

    Kicker.RootModel {
        id: menu
        autoPopulate: false
        flat: true
        sorted: true
        showSeparators: false
        showTopLevelItems: true
        showAllApps: true
        showAllAppsCategorized: false
        showRecentApps: false
        showRecentDocs: false
        showRecentFolders: false
        showPowerSession: false
        showFavoritesPlaceholder: true
        Component.onCompleted: {
            favoritesModel.initForClient("org.kde.plasma.kickoff.favorites.instance-sencium")
            refresh()
        }
    }
    Kicker.ComputerModel { id: computer }
    Kicker.RecentUsageModel { id: files; shownItems: Kicker.RecentUsageModel.OnlyDocs }
    Kicker.RunnerModel { id: runner; favoritesModel: menu.favoritesModel; mergeResults: true }
}
