/*
 © Copyright 2018-2026, The Great Rift Valley Software Company. All rights reserved.
 
 This code is proprietary code, and is not licensed for reuse.
 It is NOT to be reused or combined into any application,
 unless done so, specifically under written license from The Great Rift Valley Software Company.
 
 The Great Rift Valley Software Company: https://riftvalleysoftware.com
 */

import XCTest

/* ###################################################################################################################################### */
// MARK: - Unit Tests for the Timer Model -
/* ###################################################################################################################################### */
/**
 These will run faceless tests on the timer model.
 */
class TimerModelTests: XCTestCase {
    func testTimerBackupRestoresPresetsAndAlarmsAfterReload() throws {
        let original = TimerModel()
        let first = original.createNewTimerAtEndOf(group: 0)
        let selected = original.createNewTimerAtEndOf(group: 0)
        let emptyPreset = original.createNewTimerAtEndOf(group: 1)
        first.startingTimeInSeconds = 600
        first.warningTimeInSeconds = 90
        first.finalTimeInSeconds = 15
        first.currentTime = 30
        selected.startingTimeInSeconds = 120
        selected.finalTimeInSeconds = 20
        selected.isSelected = true
        original[0].displayType = .circular
        original[0].soundType = .soundVibrate(soundFileName: "/PreviousInstall/Timer.app/Alarms/01-low-beep.mp3")
        original[0].transitionSoundFilename = "/PreviousInstall/Timer.app/Sounds/Beep-001.mp3"
        original[1].soundType = .vibrate

        let preferences = RiValT_TimerBackup.Preferences(startTimerImmediately: false, displayToolbar: true,
                                                        autoHideToolbar: false, oneTapEditing: true, combineTimers: false)
        let data = try RiValT_TimerBackup(model: original, preferences: preferences).encoded()
        let backup = try RiValT_TimerBackup.decode(data)
        XCTAssertEqual(backup.preferences, preferences)
        XCTAssertEqual(backup.timerCount, 3)
        XCTAssertEqual(backup.groupCount, 2)

        let restored = TimerModel()
        restored.asArray = backup.persistentTimerModel
        // Exercise the existing persistence round trip, including timers that have never run.
        let relaunched = TimerModel()
        relaunched.asArray = restored.asArray
        XCTAssertEqual(relaunched.allTimers.map(\.id), [first.id, selected.id, emptyPreset.id])
        XCTAssertEqual(relaunched.selectedTimer?.id, selected.id)
        XCTAssertEqual(relaunched.allTimers.map(\.startingTimeInSeconds), [600, 120, 0])
        XCTAssertEqual(relaunched.allTimers.map(\.warningTimeInSeconds), [90, 0, 0])
        XCTAssertEqual(relaunched.allTimers.map(\.finalTimeInSeconds), [15, 20, 0])
        XCTAssertEqual(relaunched.allTimers.map(\.currentTime), [600, 120, 0])
        XCTAssertTrue(relaunched.allTimers.allSatisfy { $0.timerMode == .stopped })
        XCTAssertEqual(relaunched[0].displayType, .circular)
        XCTAssertEqual(relaunched[0].transitionSoundFilename, "Beep-001.mp3")
        guard case .soundVibrate(let filename) = relaunched[0].soundType,
              case .vibrate = relaunched[1].soundType else {
            return XCTFail("Expected both groups to keep their alarm modes")
        }
        XCTAssertEqual(filename, "01-low-beep.mp3")
    }

    func testTimerBackupRejectsUnsupportedVersionAndInvalidPreset() throws {
        let model = TimerModel()
        model.createNewTimerAtEndOf(group: 0)
        let preferences = RiValT_TimerBackup.Preferences(startTimerImmediately: true, displayToolbar: true,
                                                        autoHideToolbar: true, oneTapEditing: true, combineTimers: true)
        let data = try RiValT_TimerBackup(model: model, preferences: preferences).encoded()
        var backup = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        backup["version"] = 999
        XCTAssertThrowsError(try RiValT_TimerBackup.decode(JSONSerialization.data(withJSONObject: backup))) { error in
            guard case RiValT_TimerBackup.BackupError.unsupportedVersion = error else {
                return XCTFail("Expected unsupported backup version, got \(error)")
            }
        }

        backup["version"] = 1
        var groups = try XCTUnwrap(backup["groups"] as? [[String: Any]])
        var timers = try XCTUnwrap(groups[0]["timers"] as? [[String: Any]])
        timers[0]["duration"] = -1
        groups[0]["timers"] = timers
        backup["groups"] = groups
        XCTAssertThrowsError(try RiValT_TimerBackup.decode(JSONSerialization.data(withJSONObject: backup)))
    }

    func testCombinedCountdownFromEachTimer() {
        let model = TimerModel()
        let timers = [600, 120, 30].enumerated().map { index, duration in
            let timer = model.createNewTimer(at: IndexPath(item: index, section: 0))
            timer.startingTimeInSeconds = duration
            return timer
        }
        let individual = timers.map { TimerCountdown($0, combineTimers: false).remaining }
        let combined = timers.map { TimerCountdown($0, combineTimers: true).remaining }
        XCTAssertEqual(individual, [600, 120, 30])
        XCTAssertEqual(combined, [750, 150, 30])

        let countdown = TimerCountdown(timers[0], combineTimers: true)
        XCTAssertEqual(countdown.totalDuration, 750)
        for (elapsed, index, remaining) in [(599, 0, 1), (600, 1, 120), (719, 1, 1),
                                            (720, 2, 30), (750, 2, 0)] {
            let position = countdown.position(atElapsedTime: elapsed)
            XCTAssertIdentical(position.timer, timers[index])
            XCTAssertEqual(position.remaining, remaining)
        }

        timers[1].currentTime = 85
        XCTAssertEqual(TimerCountdown(timers[1], combineTimers: true).remaining, 115)
        XCTAssertEqual(TimerCountdown(timers[1], combineTimers: false).remaining, 85)
        XCTAssertEqual(timers.map(\.startingTimeInSeconds), [600, 120, 30])
    }

    func testRemoveSelectedGroup() {
        let model = TimerModel()
        for section in 0..<3 {
            model.createNewTimerAtEndOf(group: section)
            model.createNewTimerAtEndOf(group: section)
        }
        let groups = Array(model)
        weak let removedTimer = groups[1][1]
        groups[1][1].isSelected = true

        XCTAssertFalse(model.removeSelectedGroup(groups[0]))
        XCTAssertTrue(model.removeSelectedGroup(groups[1]))
        XCTAssertNil(removedTimer)
        XCTAssertEqual(model.map(\.id), [groups[0].id, groups[2].id])
        XCTAssertEqual(model.allTimers.filter(\.isSelected).map(\.id), [groups[0][0].id])
        XCTAssertEqual(model.allTimers.count, 4)
        XCTAssertFalse(model.removeSelectedGroup(groups[1]))

        XCTAssertTrue(model.removeSelectedGroup(groups[0]))
        XCTAssertIdentical(model.selectedTimer, groups[2].first)
        XCTAssertFalse(model.removeSelectedGroup(groups[2]))
        XCTAssertEqual(model.count, 1)
        XCTAssertEqual(model.allTimers.count, 2)
    }

    func testMoveWholeGroup() {
        let model = TimerModel()
        for section in 0..<4 {
            model.createNewTimerAtEndOf(group: section)
        }
        let selectedTimer = model.createNewTimerAtEndOf(group: 1)
        selectedTimer.isSelected = true
        let groups = Array(model)
        let timers = groups[1].allTimers

        XCTAssertTrue(model.moveGroup(from: 1, before: 4))
        XCTAssertEqual(model.map(\.id), [groups[0], groups[2], groups[3], groups[1]].map(\.id))
        XCTAssertIdentical(model[3], groups[1])
        XCTAssertIdentical(model[3][0], timers[0])
        XCTAssertIdentical(model[3][1], selectedTimer)
        XCTAssertEqual(selectedTimer.indexPath, IndexPath(item: 1, section: 3))

        XCTAssertTrue(model.moveGroup(from: 3, before: 0))
        XCTAssertTrue(model.moveGroup(from: 0, before: 2))
        XCTAssertEqual(model.map(\.id), groups.map(\.id))
        XCTAssertIdentical(model.selectedGroup, groups[1])
        XCTAssertIdentical(model.selectedTimer, selectedTimer)
        XCTAssertEqual(selectedTimer.indexPath, IndexPath(item: 1, section: 1))

        for (source, boundary) in [(1, 1), (1, 2), (-1, 0), (4, 2), (1, -1), (1, 5)] {
            XCTAssertFalse(model.moveGroup(from: source, before: boundary))
        }
        XCTAssertEqual(model.map(\.id), groups.map(\.id))
    }

    /** Insertion uses original row coordinates, even when the source row disappears. */
    func testMoveTimerIntoNewGroup() {
        for sourceSection in 0..<3 {
            for boundary in 0...3 {
                for sourceCount in 1...2 {
                    let model = TimerModel()
                    for section in 0..<3 {
                        model.createNewTimer(at: IndexPath(item: 0, section: section))
                    }
                    if sourceCount == 2 {
                        model.createNewTimer(at: IndexPath(item: 1, section: sourceSection))
                    }
                    let originalGroups = Array(model)
                    let timer = model[sourceSection][0]
                    timer.isSelected = true
                    let moved = model.moveTimerToNewGroup(from: IndexPath(item: 0, section: sourceSection), before: boundary)
                    var expectedGroups = originalGroups
                    expectedGroups.insert(moved.group!, at: boundary)
                    expectedGroups.removeAll { $0.isEmpty }
                    XCTAssertIdentical(moved, timer)
                    XCTAssertEqual(model.count, sourceCount == 1 ? 3 : 4)
                    XCTAssertEqual(model.allTimers.count, sourceCount == 1 ? 3 : 4)
                    XCTAssertEqual(moved.group?.count, 1)
                    XCTAssertIdentical(model.selectedTimer, timer)
                    for (index, group) in expectedGroups.enumerated() {
                        XCTAssertIdentical(model[index], group)
                        XCTAssertEqual(group.index, index)
                    }
                }
            }
        }
    }

    /* ################################################################## */
    /**
     This just creates a timer model, and ensures that it's empty
     */
    func testSimpleInstantiation() {
        print("TimerModelTests.testSimpleInstantiation (START)")
        let timerModel = TimerModel()
        XCTAssertTrue(timerModel.isEmpty)
        XCTAssertTrue(timerModel.allTimers.isEmpty)
        print("TimerModelTests.testSimpleInstantiation (END)\n")
    }
    
    /* ################################################################## */
    /**
     This just creates one timer, and makes sure that it has everything we expect.
     It tests the various ways that we can reference the groups and timers.
     */
    func testCreateSimple() {
        print("TimerModelTests.testCreateSimple (START)")
        let timerModel = TimerModel()
        let timer = timerModel.createNewTimer(at: IndexPath(item: 0, section: 0))
        timer.startingTimeInSeconds = 10
        timer.warningTimeInSeconds = 5
        timer.finalTimeInSeconds = 2
        XCTAssertFalse(timerModel.isEmpty)
        XCTAssertEqual(timerModel.count, 1)
        XCTAssertEqual(timerModel[0].count, 1)
        XCTAssertIdentical(timerModel.allTimers.first, timer)
        XCTAssertIdentical(timerModel[0].allTimers.first, timer)
        XCTAssertIdentical(timerModel[0][0], timer)
        XCTAssertIdentical(timerModel[0], timer.group)
        XCTAssertIdentical(timerModel, timer.model)
        XCTAssertIdentical(timerModel.allTimers.first, timer)
        XCTAssertIdentical(timerModel[indexPath: IndexPath(item: 0, section: 0)], timer)
        XCTAssertEqual(timerModel.allTimers.first?.startingTimeInSeconds, timer.startingTimeInSeconds)
        XCTAssertEqual(timerModel.allTimers.first?.startingTimeInSeconds, 10)
        XCTAssertEqual(timerModel[0].allTimers.first?.warningTimeInSeconds, timer.warningTimeInSeconds)
        XCTAssertEqual(timerModel[0].allTimers.first?.warningTimeInSeconds, 5)
        XCTAssertEqual(timerModel[0][0].finalTimeInSeconds, timer.finalTimeInSeconds)
        XCTAssertEqual(timerModel[0][0].finalTimeInSeconds, 2)
        XCTAssertEqual(timer.group?.allTimers.first?.finalTimeInSeconds, 2)
        XCTAssertEqual(timer.model?.allTimers.first?.finalTimeInSeconds, 2)
        XCTAssertEqual(timer.group?.model?.allTimers.first?.finalTimeInSeconds, 2)
        timerModel[0][0].finalTimeInSeconds = 3
        XCTAssertEqual(timer.group?.model?.allTimers.first?.finalTimeInSeconds, 3)
        print("TimerModelTests.testCreateSimple (END)\n")
    }
    
    /* ################################################################## */
    /**
     This makes sure that everything is put where it's supposed to be, and that the iterators are working properly.
     */
    func testCreateMultiple() {
        print("TimerModelTests.testCreateMultiple (START)")
        let timerModel = TimerModel()
        
        // We fill 4 groups of timers.
        for groupIndex in 0..<5 {
            for timerIndex in 0..<TimerGroup.maxTimersInGroup {
                let indexPath = IndexPath(item: timerIndex, section: groupIndex)
                let timer = timerModel.createNewTimer(at: indexPath)
                // This allows us to make sure the timers are the proper ones (We could use the ID, but this also tests the setting of the timer values).
                let timeComp = 4 + (groupIndex * TimerGroup.maxTimersInGroup) + timerIndex
                timer.startingTimeInSeconds = timeComp
                timer.warningTimeInSeconds = timeComp / 2
                timer.finalTimeInSeconds = timeComp / 4
                
                let referencedTimer = timerModel.getTimer(at: indexPath)
                XCTAssertIdentical(referencedTimer, timer)
                XCTAssertIdentical(timer.group?.model?[indexPath: indexPath], referencedTimer)
                XCTAssertIdentical(timer.model?[indexPath: indexPath], timer)
            }
        }
        
        XCTAssertEqual(timerModel.count, 5)
        XCTAssertEqual(timerModel.allTimers.count, TimerGroup.maxTimersInGroup * 5)
        timerModel.forEach { XCTAssertEqual($0.count, TimerGroup.maxTimersInGroup) }
        
        // Make sure that the new timers are where they are supposed to be.
        var timeComp = 4
        var expectedGroupIndex = 0
        timerModel.forEach { group in
            var expectedTimerIndex = 0
            group.forEach { timer in
                if let indexPath = timer.indexPath {
                    XCTAssertEqual(indexPath, IndexPath(item: expectedTimerIndex, section: expectedGroupIndex))
                    XCTAssertEqual(timer.startingTimeInSeconds, timeComp)
                    XCTAssertEqual(timer.warningTimeInSeconds, timeComp / 2)
                    XCTAssertEqual(timer.finalTimeInSeconds, timeComp / 4)
                    
                    let referencedTimer = timerModel.getTimer(at: indexPath)
                    XCTAssertIdentical(referencedTimer, timer)
                    XCTAssertIdentical(timer.group?.model?[indexPath: indexPath], referencedTimer)
                    XCTAssertIdentical(timer.model?[indexPath: indexPath], timer)
                    timeComp += 1
                } else {
                    XCTFail(#function + ": unexpected nil indexPath")
                }
                expectedTimerIndex += 1
            }
            expectedGroupIndex += 1
        }
        
        print("TimerModelTests.testCreateMultiple (END)\n")
    }
    
    /* ################################################################## */
    /**
     This inserts timers into a model, and ensures that they are where they are supoosed to be, and that other timers move to make room.
     */
    func testInsert() {
        print("TimerModelTests.testInsert (START)")
        let timerModel = TimerModel()
        
        for groupIndex in 0..<5 {
            // We don't "max out" each row, so we can insert. If we max out, we get runtime errors.
            for timerIndex in 0..<(TimerGroup.maxTimersInGroup - 1) {
                let indexPath = IndexPath(item: timerIndex, section: groupIndex)
                let timer = timerModel.createNewTimer(at: indexPath)
                let timeComp = 4 + (groupIndex * TimerGroup.maxTimersInGroup) + timerIndex
                timer.startingTimeInSeconds = timeComp
                timer.warningTimeInSeconds = timeComp / 2
                timer.finalTimeInSeconds = timeComp / 4
            }
        }
        
        // Insert a new timer into the middle of the model.
        let firstTimerIndexPath = IndexPath(item: 1, section: 2)
        let firstTimer = timerModel.createNewTimer(at: firstTimerIndexPath)
        
        XCTAssertNotNil(firstTimer)
        XCTAssertEqual(firstTimer.indexPath, firstTimerIndexPath)
        XCTAssertEqual(firstTimer.startingTimeInSeconds, 0)

        // Make sure that the one after it, is the one that used to be where it is.
        let compTimerIndexPath = IndexPath(item: firstTimerIndexPath.item + 1, section: firstTimerIndexPath.section)
        let compTimer = timerModel[indexPath: compTimerIndexPath]
        XCTAssertEqual(compTimer.indexPath, compTimerIndexPath)
        let timeComp = 4 + (compTimerIndexPath.section * TimerGroup.maxTimersInGroup) + compTimerIndexPath.item - 1
        XCTAssertEqual(compTimer.startingTimeInSeconds, timeComp)

        // Make sure the one before, was left alone.
        let compTimer2IndexPath = IndexPath(item: firstTimerIndexPath.item - 1, section: firstTimerIndexPath.section)
        let compTimer2 = timerModel[indexPath: compTimer2IndexPath]
        XCTAssertEqual(compTimer2.indexPath, compTimer2IndexPath)
        let timeComp2 = 4 + (compTimer2IndexPath.section * TimerGroup.maxTimersInGroup) + compTimer2IndexPath.item
        XCTAssertEqual(compTimer2.startingTimeInSeconds, timeComp2)

        // Add a timer to the end of an existing group.
        let secondTimerIndex = 3
        let secondTimer = timerModel.createNewTimerAtEndOf(group: secondTimerIndex)
        XCTAssertEqual(secondTimer.indexPath, IndexPath(item: TimerGroup.maxTimersInGroup - 1, section: secondTimerIndex))
        XCTAssertEqual(timerModel[secondTimerIndex].last?.startingTimeInSeconds, 0)
        XCTAssertIdentical(timerModel[secondTimerIndex].last, secondTimer)

        // Create a new group at the end of the model (group end).
        let thirdTimerIndex = 5
        let thirdTimer = timerModel.createNewTimerAtEndOf(group: thirdTimerIndex)
        XCTAssertEqual(thirdTimer.indexPath, IndexPath(item: 0, section: thirdTimerIndex))
        XCTAssertEqual(timerModel[thirdTimerIndex].last?.startingTimeInSeconds, 0)
        XCTAssertIdentical(timerModel[thirdTimerIndex].last, thirdTimer)

        // Create a new group at the end of the model (index path).
        let fourthTimerIndexPath = IndexPath(item: 0, section: 6)
        let fourthTimer = timerModel.createNewTimer(at: fourthTimerIndexPath)
        XCTAssertEqual(fourthTimer.indexPath, fourthTimerIndexPath)
        XCTAssertEqual(timerModel[indexPath: fourthTimerIndexPath].startingTimeInSeconds, 0)
        XCTAssertIdentical(timerModel[fourthTimerIndexPath.section].first, fourthTimer)

        print("TimerModelTests.testInsert (END)\n")
    }
    
    /* ################################################################## */
    /**
     This tests deletion of timers, using either the indexpath, or direct deletion from a timer instance.
     It also makes sure that a group is deleted, if all its timers are removed.
     */
    func testDelete() {
        print("TimerModelTests.testDelete (START)")
        let timerModel = TimerModel()
        
        // We fill 4 groups of timers.
        for groupIndex in 0..<5 {
            for timerIndex in 0..<TimerGroup.maxTimersInGroup {
                let timer = timerModel.createNewTimer(at: IndexPath(item: timerIndex, section: groupIndex))
                let timeComp = 4 + (groupIndex * TimerGroup.maxTimersInGroup) + timerIndex
                timer.startingTimeInSeconds = timeComp
                timer.warningTimeInSeconds = timeComp / 2
                timer.finalTimeInSeconds = timeComp / 4
            }
        }
        
        let deletePath = IndexPath(item: 2, section: 2)
        let deletedTimer = timerModel.removeTimer(from: deletePath)
        XCTAssertNotNil(deletedTimer)
        XCTAssertEqual(TimerGroup.maxTimersInGroup - 1, timerModel[deletePath.section].count)
        let replacement = timerModel[indexPath: deletePath]
        XCTAssertNotNil(replacement)
        var previous = timerModel[indexPath: IndexPath(item: 1, section: 2)]
        XCTAssertNotNil(previous)
        XCTAssertNotEqual(replacement, deletedTimer)
        XCTAssertNotEqual(previous, deletedTimer)
        XCTAssertEqual(replacement.startingTimeInSeconds, deletedTimer.startingTimeInSeconds + 1)
        XCTAssertEqual(previous.startingTimeInSeconds, deletedTimer.startingTimeInSeconds - 1)
        XCTAssertTrue(replacement.delete())
        XCTAssertEqual(TimerGroup.maxTimersInGroup - 2, timerModel[deletePath.section].count)
        XCTAssertIdentical(previous, timerModel[deletePath.section].last)
        XCTAssertTrue(previous.delete())
        previous = timerModel[indexPath: IndexPath(item: 0, section: 2)]
        XCTAssertIdentical(previous, timerModel[deletePath.section].last)
        XCTAssertTrue(previous.delete())
        XCTAssertEqual(timerModel.count, 4)
        XCTAssertEqual(timerModel[deletePath.section][0].startingTimeInSeconds, 4 + (3 * TimerGroup.maxTimersInGroup))
        print("TimerModelTests.testDelete (END)\n")
    }
    
    /* ################################################################## */
    /**
     This moves some timers around. It will move from full groups, to ones with one slot,
     then it will create new groups, and remove all the timers from a group, causing the group to be removed.
     */
    func testMove() {
        print("TimerModelTests.testMove (START)")
        let timerModel = TimerModel()
        var fullGroups = [Int]()
        var availableGroups = [Int]()
        
        // We fill 4 groups of timers, but every other group has 1 less timer (gives room to move).
        for groupIndex in 0..<5 {
            for timerIndex in 0..<(0 == (groupIndex % 2) ? TimerGroup.maxTimersInGroup : TimerGroup.maxTimersInGroup - 1) {
                let timer = timerModel.createNewTimer(at: IndexPath(item: timerIndex, section: groupIndex))
                let timeComp = 4 + (groupIndex * TimerGroup.maxTimersInGroup) + timerIndex
                timer.startingTimeInSeconds = timeComp
                timer.warningTimeInSeconds = timeComp / 2
                timer.finalTimeInSeconds = timeComp / 4
            }
            
            if 0 == (groupIndex % 2) {
                fullGroups.append(groupIndex)
            } else {
                availableGroups.append(groupIndex)
            }
        }
        
        // Basic move inside the existing rows (going back)
        let from1 = IndexPath(item: 2, section: fullGroups[0])
        let to1 = IndexPath(item: 0, section: availableGroups[0])
        
        XCTAssertFalse(timerModel.canInsertTimer(at: IndexPath(item: 0, section: fullGroups[0])))
        XCTAssertTrue(timerModel.canInsertTimer(at: to1))
        
        let timer1 = timerModel.getTimer(at: from1)
        timerModel.moveTimer(from: from1, to: to1)
        let timer2 = timerModel.getTimer(at: to1)
        
        XCTAssertIdentical(timer1, timer2)
        XCTAssertEqual(timerModel[indexPath: to1].startingTimeInSeconds, 6 + (from1.section * TimerGroup.maxTimersInGroup))
        
        // Create a new section
        let from2 = IndexPath(item: 0, section: fullGroups[1])
        let to2 = IndexPath(item: 0, section: 5)
        
        XCTAssertTrue(timerModel.canInsertTimer(at: to2))
        XCTAssertFalse(timerModel.canInsertTimer(at: from2))
        XCTAssertFalse(timerModel.canInsertTimer(at: IndexPath(item: 1, section: 5)))

        let timer3 = timerModel.getTimer(at: from2)
        XCTAssertEqual(timerModel.count, 5)
        XCTAssertTrue(timerModel.canInsertTimer(at: to2))
        timerModel.moveTimer(from: from2, to: to2)
        XCTAssertEqual(timerModel.count, 6)
        let timer4 = timerModel.getTimer(at: to2)
        
        XCTAssertIdentical(timer3, timer4)
        XCTAssertEqual(timerModel[indexPath: to2].startingTimeInSeconds, 4 + (from2.section * TimerGroup.maxTimersInGroup))

        // Make a few moves that empty out the first group (meaning it gets removed).
        let from3 = IndexPath(item: 0, section: 0)
        let to3 = IndexPath(item: 1, section: to2.section)
        let from4 = IndexPath(item: 0, section: 0)
        let to4 = IndexPath(item: 2, section: to2.section)
        let from5 = IndexPath(item: 0, section: 0)
        let to5 = IndexPath(item: 3, section: to2.section)

        let soonToBeFirst = timerModel.getTimer(at: IndexPath(item: 0, section: 1))
        XCTAssertEqual(timerModel.count, 6)
        XCTAssertTrue(timerModel.canInsertTimer(at: to3))
        let newFirst = timerModel.moveTimer(from: from3, to: to3)
        XCTAssertEqual(timerModel.count, 6)
        let movedNewFirst = timerModel[indexPath: to3]
        XCTAssertTrue(timerModel.canInsertTimer(at: to4))
        timerModel.moveTimer(from: from4, to: to4)
        XCTAssertEqual(timerModel.count, 6)
        XCTAssertTrue(timerModel.canInsertTimer(at: to5))
        timerModel.moveTimer(from: from5, to: to5)
        XCTAssertFalse(timerModel.canInsertTimer(at: to5))
        XCTAssertEqual(timerModel.count, 5)
        XCTAssertIdentical(timerModel.getTimer(at: IndexPath(item: 0, section: 0)), soonToBeFirst)
        XCTAssertNotIdentical(newFirst, soonToBeFirst)
        XCTAssertIdentical(movedNewFirst, newFirst)

        let from6 = IndexPath(item: 0, section: 0)
        let to6 = IndexPath(item: 2, section: 0)
        XCTAssertFalse(timerModel.canInsertTimer(at: to6))
        XCTAssertTrue(timerModel.canInsertTimer(at: to6, from: from6))
        timerModel.moveTimer(from: from6, to: to6)

        print("TimerModelTests.testMove (END)\n")
    }
}
