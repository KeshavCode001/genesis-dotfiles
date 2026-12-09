import QtQuick
import Quickshell

Scope {
    id: root
    required property real targetValue
    property int duration: 180
    property int easing: Easing.OutCubic
    property real value: targetValue

    property bool initialized: false
    property bool active: false
    property real startValue: 0
    property real elapsedMs: 0
    property int lastSample: 0

    Component.onCompleted: {
        value = targetValue;
        initialized = true;
    }

    onTargetValueChanged: {
        if (!initialized) return;
        startValue = value;
        elapsedMs = 0;
        lastSample = 0;
        active = duration > 0 && startValue !== targetValue;
        if (!active) value = targetValue;
    }

    function ease(progress) {
        const remaining = 1 - progress;
        switch (easing) {
        case Easing.OutQuad:
            return 1 - remaining * remaining;
        case Easing.OutBack:
            return 1 + 2.70158 * Math.pow(progress - 1, 3) + 1.70158 * Math.pow(progress - 1, 2);
        case Easing.Linear:
            return progress;
        default:
            return 1 - remaining * remaining * remaining;
        }
    }

    FrameAnimation {
        running: root.active
        onTriggered: {
            root.elapsedMs += frameTime * 1000;
            if (root.elapsedMs >= root.duration) {
                root.value = root.targetValue;
                root.active = false;
                return;
            }
            const interval = 1000 / Theme.shellAnimationFps;
            const sample = Math.floor((root.elapsedMs + 0.5) / interval);
            if (sample <= root.lastSample) return;
            root.lastSample = sample;
            const progress = Math.min(1, sample * interval / root.duration);
            root.value = root.startValue + (root.targetValue - root.startValue) * root.ease(progress);
        }
    }
}
