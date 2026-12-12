#ifndef ABSTRACTSENSOR_A_H
#define ABSTRACTSENSOR_A_H

#include <QtDBus/QDBusAbstractAdaptor>

class AbstractSensorChannelAdaptor : public QDBusAbstractAdaptor
{
public:
    explicit AbstractSensorChannelAdaptor(QObject *parent)
        : QDBusAbstractAdaptor(parent)
    {
    }
};

#endif
