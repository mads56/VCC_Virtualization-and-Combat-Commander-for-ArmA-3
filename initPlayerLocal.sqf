/*
    VCC Friendly Group Tracker (Visual Only)
    File: initPlayerLocal.sqf
    Description: Purely visual markers. Includes logic to prevent script stacking on restart.
*/

private _configSimDistance = 1200; 
private _configBaseInterval = 2;   
private _configSortInterval = 10;  

waitUntil { !isNull player && player == player };

// --- FIX 1: MOVE SERVER TERMINATION TO INIT.SQF ---
// Do not handle VCC_TERMINATE_OLD_LOOP here if you can help it.
// However, if you must keep it here, ensure ONLY the server runs it once:
if (isServer) then {
    VCC_TERMINATE_OLD_LOOP = true;
    publicVariable "VCC_TERMINATE_OLD_LOOP";
    
    // We spawn a separate thread to turn the kill-switch off later
    // so it doesn't block the rest of this script from starting.
    [] spawn {
        sleep 15; // Give old loops 5 seconds to wake up and exit
        VCC_TERMINATE_OLD_LOOP = false;
        publicVariable "VCC_TERMINATE_OLD_LOOP";
    };
};

// --- FIX 2: PRE-EMPTIVE MARKER CLEANUP ---
// On restart, local markers from the previous session might still exist. 
// This wipes the slate clean before the loop starts.
{
    if (_x find "vcc_mkr_" == 0) then { deleteMarkerLocal _x; };
} forEach allMapMarkers;

[_configSimDistance, _configBaseInterval, _configSortInterval] spawn {
    params ["_simDistance", "_baseInterval", "_sortInterval"];
    
    private _activeMarkers = [];
    private _nextSortTime = time + _sortInterval;

    // Small delay to ensure the "Kill Switch" from an old session has cleared
    sleep 1; 

    while {true} do {
        // --- FIX 3: THE EXIT CHECK ---
        if (!isNil "VCC_TERMINATE_OLD_LOOP" && {VCC_TERMINATE_OLD_LOOP}) exitWith {
            // Cleanup markers before the script dies
            { deleteMarkerLocal _x; } forEach _activeMarkers;
            diag_log "VCC: Player Tracker Loop Terminated.";
        };

        private _mySide = side (group player);
        private _currentIterationMarkers = [];

        // --- STAGGERED SORTING ---
        if (time > _nextSortTime) then {
            private _tracked = missionNamespace getVariable ["VCC_TrackedGroups", []];
            if (count _tracked > 0) then {
                _tracked = [_tracked, [], {player distance (leader _x)}, "ASCEND"] call BIS_fnc_sortBy;
                missionNamespace setVariable ["VCC_TrackedGroups", _tracked];
            };
            _nextSortTime = time + _sortInterval;
        };

        // --- MARKER PROCESSING ---
        {
            private _grp = _x;
            if (!isNull (leader _grp) && {alive (leader _grp)}) then {
                
                private _grpSide = side _grp;
                // Optimization: Unique ID based on group string
                private _mkrName = format ["vcc_mkr_%1", _grp];
                _currentIterationMarkers pushBack _mkrName;

                if (getMarkerColor _mkrName == "") then {
                    createMarkerLocal [_mkrName, getPosATL (leader _grp)];
                    _mkrName setMarkerShapeLocal "ICON";
                };

                _mkrName setMarkerPosLocal (getPosATL (leader _grp));
                
                // Icon Type
                private _type = "u_installation";
                switch (_grpSide) do {
                    case west: { _type = "b_inf"; };
                    case east: { _type = "o_inf"; };
                    case resistance: { _type = "n_inf"; };
                };
                _mkrName setMarkerTypeLocal _type;

                // Color Coding
                private _color = switch (_grpSide) do {
                    case west: { "ColorBlue" };
                    case east: { "ColorRed" };
                    case resistance: { "ColorGreen" };
                    case civilian: { "ColorWhite" };
                    default { "ColorGrey" };
                };
                
                if (getMarkerColor _mkrName != _color) then { _mkrName setMarkerColorLocal _color; };
                
                private _order = _grp getVariable ["VCC_Order", "IDLE"];
                _mkrName setMarkerTextLocal format ["%1 [%2]", groupId _grp, _order];
            };
        } forEach allGroups;

        // --- CLEANUP ---
        {
            if !(_x in _currentIterationMarkers) then {
                deleteMarkerLocal _x;
            };
        } forEach _activeMarkers;

        _activeMarkers = _currentIterationMarkers;
        sleep _baseInterval;
    };
};

// Player Passive Settings
player setCustomAimCoef 0.25;
player enableStamina false;

player addEventHandler ["Respawn", {
    params ["_unit", "_corpse"];
    _unit enableStamina false;
    _unit setCustomAimCoef 0.25;
}];