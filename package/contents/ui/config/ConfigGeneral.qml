import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM
import "../../code/cache.js" as Cache

KCM.SimpleKCM {
    id: page

    property alias cfg_refreshMinutes: refreshBox.value
    property alias cfg_notifications: notifyBox.checked
    property alias cfg_privacyMode: privacyBox.checked
    property alias cfg_compactNumbers: compactBox.checked
    property alias cfg_slideAuto: slideAutoBox.checked
    property alias cfg_slideSeconds: slideBox.value

    Kirigami.FormLayout {
        QQC2.SpinBox {
            id: refreshBox
            Kirigami.FormData.label: i18n("Refresh every:")
            from: 1
            to: 240
            textFromValue: (v, locale) => i18np("%1 minute", "%1 minutes", v)
            valueFromText: (text, locale) => parseInt(text, 10)
        }
        QQC2.CheckBox {
            id: notifyBox
            Kirigami.FormData.label: i18n("Notifications:")
            text: i18n("Notify when overdue items increase")
        }
        QQC2.CheckBox {
            id: compactBox
            Kirigami.FormData.label: i18n("Numbers:")
            text: i18n("Abbreviate large amounts (12.5K, 1.2M)")
        }
        QQC2.CheckBox {
            id: privacyBox
            Kirigami.FormData.label: i18n("Privacy:")
            text: i18n("Hide amounts (for screen sharing)")
        }
        QQC2.CheckBox {
            id: slideAutoBox
            Kirigami.FormData.label: i18n("Full screen:")
            text: i18n("Flip to the next card automatically")
        }
        QQC2.SpinBox {
            id: slideBox
            Kirigami.FormData.label: i18n("Show each card for:")
            enabled: slideAutoBox.checked
            from: 5
            to: 600
            stepSize: 5
            textFromValue: (v, locale) => i18np("%1 second", "%1 seconds", v)
            valueFromText: (text, locale) => parseInt(text, 10)
        }
        QQC2.Label {
            Layout.maximumWidth: Kirigami.Units.gridUnit * 22
            wrapMode: Text.WordWrap
            font: Kirigami.Theme.smallFont
            opacity: 0.75
            text: i18n("Keys in full screen: ← → flip, Space pause, G whole page / one card, F5 refresh, Esc leave.")
        }
        QQC2.Button {
            Kirigami.FormData.label: i18n("Offline cache:")
            text: i18n("Clear cached data")
            icon.name: "edit-clear-history"
            onClicked: { Cache.clearPrefix(""); text = i18n("Cleared"); enabled = false; }
        }
    }
}
