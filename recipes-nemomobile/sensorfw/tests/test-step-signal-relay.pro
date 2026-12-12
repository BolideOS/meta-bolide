TEMPLATE = app
CONFIG += console c++14
CONFIG -= app_bundle
QT += core dbus testlib

isEmpty(SENSORFW_SOURCE) {
    error(SENSORFW_SOURCE must point to the patched SensorFW source tree)
}

INCLUDEPATH += \
    $$PWD/include \
    $$SENSORFW_SOURCE/sensors/stepcountersensor \
    $$SENSORFW_SOURCE/datatypes \
    $$SENSORFW_SOURCE

SOURCES += \
    $$PWD/test-step-signal-relay.cpp \
    $$SENSORFW_SOURCE/sensors/stepcountersensor/stepcountersensor_a.cpp \
    $$SENSORFW_SOURCE/datatypes/unsigned.cpp

HEADERS += \
    $$SENSORFW_SOURCE/sensors/stepcountersensor/stepcountersensor_a.h \
    $$SENSORFW_SOURCE/datatypes/unsigned.h \
    $$SENSORFW_SOURCE/datatypes/timedunsigned.h

TARGET = test-step-signal-relay
