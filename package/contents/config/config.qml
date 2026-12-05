import QtQuick
import org.kde.plasma.configuration

ConfigModel {
    ConfigCategory {
        name: i18n("Connection")
        icon: "network-server-database"
        source: "config/ConfigConnection.qml"
    }
    ConfigCategory {
        name: i18n("Cards")
        icon: "view-grid"
        source: "config/ConfigCards.qml"
    }
    ConfigCategory {
        name: i18n("General")
        icon: "preferences-system"
        source: "config/ConfigGeneral.qml"
    }
}
