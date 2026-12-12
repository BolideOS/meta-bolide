QT += core dbus gui quick
CONFIG += console c++11
CONFIG -= app_bundle
TEMPLATE = app
TARGET = tst-bolide-compositor-power

INCLUDEPATH += .

HEADERS += \
    lipstickcompositor.h \
    bolidecompositorpoweradaptor.h

SOURCES += \
    tst_compositor_power.cpp \
    bolidecompositorpoweradaptor.cpp

LIBS += -lrt
