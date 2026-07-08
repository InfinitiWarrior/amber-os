import QtQuick 2.0;
import calamares.slideshow 1.0;

Presentation {
    id: presentation

    Timer {
        interval: 5000
        running: presentation.activatedInCalamares
        repeat: true
        onTriggered: presentation.goToNextSlide()
    }

    Slide {
        Text {
            anchors.centerIn: parent
            text: "Installing amber-os"
            color: "#ffb000"
            font.pixelSize: 28
        }
    }
    Slide {
        Text {
            anchors.centerIn: parent
            text: "A rolling, Arch-based system"
            color: "#ffd166"
            font.pixelSize: 20
        }
    }
}
