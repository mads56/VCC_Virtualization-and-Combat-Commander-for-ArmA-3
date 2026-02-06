/*
    VCC_groupTracker.sqf
    Draws icons on the map for virtualized/cached groups.
*/
if (!hasInterface) exitWith {};

// Wait for the system to initialize
waitUntil { !isNil "VCC_TrackedGroups" };

((findDisplay 12) displayCtrl 51) ctrlAddEventHandler ["Draw", {
    params ["_map"];

    {
        private _grp = _x;
        private _leader = leader _grp;
        
        // Only track groups that are still alive and have units
        if (!isNull _grp && {count (units _grp) > 0}) then {
            
            private _pos = getPosVisual _leader;
            private _sideColor = [0, 0.3, 0.6, 1]; // Default Blue
            
            if (side _grp == east) then { _sideColor = [0.5, 0, 0, 1]; };
            if (side _grp == resistance) then { _sideColor = [0, 0.5, 0, 1]; };

            // Determine Icon based on group type variable (set during spawn)
            private _icon = "\A3\ui_f\data\map\markers\nato\b_inf.paa";
            
            // Draw the icon on the map
            _map drawIcon [
                _icon,
                _sideColor,
                _pos,
                24,
                24,
                getDirVisual _leader,
                "", // No text to keep map clean, add (format ["%1", count units _grp]) for unit counts
                1,
                0.03,
                "TahomaB",
                "right"
            ];
        };
    } forEach VCC_TrackedGroups;
}];

diag_log "VCC: Group Tracker Active.";