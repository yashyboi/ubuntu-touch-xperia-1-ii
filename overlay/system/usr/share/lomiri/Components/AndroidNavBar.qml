import QtQuick 2.12
import Lomiri.Components 1.3
import GSettings 1.0

Item {
    id: root

    property var stageRef
    property var launcherRef
    // Set by Shell.qml in desktop (windowed) usage: Android-style navigation makes no
    // sense with a pointer and an external monitor, so fall back to stock Lomiri.
    property bool suppressed: false
    property string navMode: suppressed ? "lomiri" : (pdx203Settings.navigationMode || "lomiri")
    readonly property bool isAndroidNav: navMode === "gesture" || navMode === "buttons"
    readonly property int barHeight: navMode === "buttons" ? units.gu(6) : (navMode === "gesture" ? units.gu(3) : 0)

    signal backRequested()
    signal homeRequested()
    signal recentsRequested()

    GSettings {
        id: pdx203Settings
        schema.id: "com.pdx203.settings"
    }

    anchors.fill: parent
    visible: isAndroidNav
    z: 100

    // 3-Button Navigation Bar
    Rectangle {
        id: buttonBar
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        height: units.gu(6)
        visible: root.navMode === "buttons"
        color: "#FF111111"

        Row {
            anchors.centerIn: parent
            spacing: units.gu(9)

            // Back button
            Item {
                width: units.gu(6)
                height: units.gu(5)
                Icon {
                    anchors.centerIn: parent
                    width: units.gu(2.5)
                    height: units.gu(2.5)
                    name: "back"
                    color: "#FFFFFF"
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.backRequested()
                }
            }

            // Home / App Drawer button
            Item {
                width: units.gu(6)
                height: units.gu(5)
                Rectangle {
                    anchors.centerIn: parent
                    width: units.gu(2.2)
                    height: units.gu(2.2)
                    radius: width / 2
                    color: "transparent"
                    border.color: "#FFFFFF"
                    border.width: units.dp(2)
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.homeRequested()
                }
            }

            // Recents (Spread) button
            Item {
                width: units.gu(6)
                height: units.gu(5)
                Rectangle {
                    anchors.centerIn: parent
                    width: units.gu(2.0)
                    height: units.gu(2.0)
                    radius: units.dp(3)
                    color: "transparent"
                    border.color: "#FFFFFF"
                    border.width: units.dp(2)
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: root.recentsRequested()
                }
            }
        }
    }

    // Gesture Navigation Bottom Pill
    Item {
        id: gestureBar
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        height: units.gu(3.5)
        visible: root.navMode === "gesture"

        Rectangle {
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: units.gu(0.8)
            }
            width: units.gu(14)
            height: units.dp(4)
            radius: height / 2
            color: "#CCFFFFFF"
        }

        MouseArea {
            anchors.fill: parent
            property real startY: 0
            property real startTime: 0
            onPressed: {
                startY = mouse.y;
                startTime = Date.now();
            }
            onReleased: {
                var dy = startY - mouse.y;
                var dt = Date.now() - startTime;
                if (dy > units.gu(2.5)) {
                    if (dt >= 250) {
                        root.recentsRequested();
                    } else {
                        root.homeRequested();
                    }
                }
            }
        }
    }

    // Gesture Navigation Left-Edge Back Swipe
    MouseArea {
        visible: root.navMode === "gesture"
        anchors {
            left: parent.left
            verticalCenter: parent.verticalCenter
        }
        width: units.gu(2)
        height: parent.height * 0.5
        property real startX: 0
        onPressed: startX = mouse.x
        onReleased: {
            if (mouse.x - startX > units.gu(3)) {
                root.backRequested();
            }
        }
    }

    // Gesture Navigation Right-Edge Back Swipe
    MouseArea {
        visible: root.navMode === "gesture"
        anchors {
            right: parent.right
            verticalCenter: parent.verticalCenter
        }
        width: units.gu(2)
        height: parent.height * 0.5
        property real startX: 0
        onPressed: startX = mouse.x
        onReleased: {
            if (startX - mouse.x > units.gu(3)) {
                root.backRequested();
            }
        }
    }
}
