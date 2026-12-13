#pragma once

#include "occurrences.h"
#include "protocol.h"
#include "selection.h"

#include <Akonadi/Collection>
#include <Akonadi/FetchJobCalendar>

#include <QFileSystemWatcher>
#include <QHash>
#include <QObject>
#include <QTimer>

#include <vector>

namespace Akonadi {
class Monitor;
}

namespace corium::calendar {

// Loads every event from Akonadi (the store behind KOrganizer) and reloads
// whenever an event, a calendar or KOrganizer's calendar selection changes.
class AkonadiSource : public QObject
{
    Q_OBJECT

public:
    explicit AkonadiSource(QObject *parent = nullptr);

    // Starts the first load. `ready` or `failed` follows.
    void start();

    [[nodiscard]] bool isReady() const { return m_ready; }

    // Occurrences in [from, to] from the calendars ticked in KOrganizer.
    [[nodiscard]] std::vector<Occurrence> occurrences(QDate from, QDate to) const;

    // The calendars the given occurrences come from.
    [[nodiscard]] std::vector<CalendarInfo> calendarsFor(const std::vector<Occurrence> &occurrences) const;

    // Asks every resource holding calendars (Google, CalDAV, ...) to sync with
    // its server. New events then arrive through the monitor like any change.
    // Returns why some couldn't (e.g. "Google: Resource is not configured").
    QStringList synchronize();

    // Whether a calendar resource is syncing, or a sync was just requested.
    [[nodiscard]] bool isSyncing() const { return m_syncing; }

Q_SIGNALS:
    void ready();
    void changed();
    void failed(const QString &message);
    void syncingChanged(bool syncing);

private:
    void reload();
    void fetchCollections();
    void fetchEvents();
    void loadSelection();
    void watchConfig();
    void updateSyncing();

    Akonadi::Monitor *m_monitor = nullptr;
    QTimer m_reloadTimer;
    QFileSystemWatcher m_configWatcher;
    QTimer m_syncGraceTimer;

    bool m_ready = false;
    bool m_loading = false;
    bool m_reloadQueued = false;
    bool m_syncing = false;

    // The calendar being loaded, swapped in once it's complete.
    Akonadi::FetchJobCalendar::Ptr m_pending;
    Akonadi::FetchJobCalendar::Ptr m_calendar;
    QHash<Akonadi::Collection::Id, Akonadi::Collection> m_pendingCollections;
    QHash<Akonadi::Collection::Id, Akonadi::Collection> m_collections;
    CalendarSelection m_selection;
};

} // namespace corium::calendar
