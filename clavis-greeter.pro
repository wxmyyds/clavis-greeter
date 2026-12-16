# SPDX-License-Identifier: GPL-3.0-only
QT += core gui network qml quick
CONFIG += c++17 console
CONFIG -= app_bundle
TARGET = clavis-greeter
SOURCES += main.cpp backend/backend.cpp
HEADERS += backend/backend.h
RESOURCES += greeter.qrc
