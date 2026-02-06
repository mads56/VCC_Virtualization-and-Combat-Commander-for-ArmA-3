/*
    VCC A-Life Routine Module - Fixed Brackets & Debug
*/

// --- 1. A-LIFE GLOBAL CONFIGURATION ---
VCC_ALIFE_DOWNTIME_START = 20; 
VCC_ALIFE_DOWNTIME_END   = 5;  
VCC_ALIFE_SLEEP_START    = 0; 
VCC_ALIFE_SLEEP_END      = 4;   
VCC_ALIFE_WATCH_CHANCE   = 0.3; 
VCC_ALIFE_STRIP_GEAR     = true; 
VCC_ALIFE_TOWN_TYPES     = ["town_big_", "town_small_", "FOB_", "main_base_"];

if (isNil "VCC_DEBUG_ALIFE") then { VCC_DEBUG_ALIFE = true; }; 

// --- 2. DEBUG SYSTEM ---
VCC_fnc_debugMarker = {
    params ["_grp"];
    if (!VCC_DEBUG_ALIFE) exitWith {};
    
    private _mkrName = format ["mkr_%1", _grp];
    
    if (getMarkerColor _mkrName == "") then {
        private _m = createMarker [_mkrName, getPosATL (leader _grp)];
        _m setMarkerSize [0.6, 0.6];
    };

    [_grp, _mkrName] spawn {
        params ["_grp", "_mkr"];
        
        while {VCC_DEBUG_ALIFE && !isNull _grp && {count (units _grp) > 0}} do {
            private _leader = leader _grp;
            private _order = _grp getVariable ["VCC_Order", "IDLE"];
            private _sim   = _grp getVariable ["VCC_LOD_State", "NONE"];
            private _isDim = if (_grp getVariable ["VCC_isDismissed", false]) then {"[OFF-DUTY]"} else {"[ON-DUTY]"};
            
            // 1. Dynamic Icon based on Order
            private _type = "mil_triangle";
            switch (_order) do {
                case "PUSH":       { _type = "mil_arrow"; };
                case "GARRISON":   { _type = "mil_box"; };
                case "PATROL":     { _type = "mil_circle"; };
                case "STALK":      { _type = "mil_ambush"; };
                case "OFF_DUTY":   { _type = "mil_end"; };
            };
            _mkr setMarkerType _type;

            // 2. Multi-Line Text Data
            // Format: [Group ID] Order (SimLevel) | Status
            _mkr setMarkerText format ["%1: %2 (%3) %4", 
                groupId _grp, 
                _order, 
                _sim, 
                _isDim
            ];

            // 3. Dynamic Color based on Side
            private _color = switch (side _grp) do {
                case west:       {"ColorBlue"};
                case east:       {"ColorRed"};
                case resistance: {"ColorGreen"};
                case civilian:   {"ColorWhite"};
                default          {"ColorGrey"};
            };
            
            // Fade the marker if they are Virtual (NONE) to differentiate from active AI
            if (_sim == "NONE") then { _mkr setMarkerAlpha 0.5; } else { _mkr setMarkerAlpha 1; };
            
            _mkr setMarkerColor _color;
            _mkr setMarkerPos (getPosATL _leader);

            sleep 4; 
        };
        deleteMarker _mkr;
    };
};

// --- HELPER FUNCTION: Find Nearest Town/Location ---
VCC_fnc_findNearestTown = {
    params ["_grp"];
    private _pos = getPosATL (leader _grp);
    private _locs = nearestLocations [_pos, ["NameCityCapital", "NameCity", "NameVillage", "NameLocal"], 2500];
    if (count _locs > 0) then { _locs select 0 } else { nil };
};

// --- 3. CORE ROUTINE LOGIC ---
VCC_fnc_getDailyRoutine = {
    params ["_grp"];
    if (isNull _grp) exitWith {};

    private _leader = leader _grp;
    if (isNull _leader) exitWith {};

    // 1. DETERMINE LOCALITY: Are we near a Strategic Objective owned by us?
    private _side = side _grp;
    private _sideColor = switch (_side) do { 
        case west: {VCC_COLOR_WEST}; 
        case east: {VCC_COLOR_EAST}; 
        case resistance: {VCC_COLOR_RES}; 
        default {"ColorWhite"}; 
    };
    
    // Find friendly objectives within 400m
    private _nearbyObjectives = VCC_Objective_Locs select {
        (getPos _x distance _leader < 400) && 
        { (getMarkerColor (_x getVariable ["VCC_MarkerName", ""])) == _sideColor }
    };

    private _atObjective = (count _nearbyObjectives > 0);
    private _targetPos = if (_atObjective) then { getPos (_nearbyObjectives select 0) } else { [0,0,0] };
    private _targetObj = if (_atObjective) then { _nearbyObjectives select 0 } else { objNull };

    // 2. TIME & TASK CALCULATIONS
    private _hour = date select 3;
    private _isDowntime = (_hour >= VCC_ALIFE_DOWNTIME_START || _hour < VCC_ALIFE_DOWNTIME_END);
    private _type = if (vehicle _leader != _leader) then {"VEHICLE"} else {"INFANTRY"};

    // --- 1. CONVENTIONAL FORCES (WEST & EAST) ---
    if (_side == west || _side == east) exitWith {
        if (_isDowntime) then {
            // Night Watch Logic
            private _isOnWatch = _grp getVariable ["VCC_onNightWatch", (random 1 < VCC_ALIFE_WATCH_CHANCE)];
            _grp setVariable ["VCC_onNightWatch", _isOnWatch, true];

            if (_isOnWatch) then {
                // Stay and Guard
                private _taskPos = if (_atObjective) then { _targetPos } else { locationPosition ([_grp] call VCC_fnc_findNearestTown) };
                [_grp, _taskPos] spawn VCC_fnc_garrisonGroup;
            } else {
                // Go Off-Duty
                if (_atObjective) then {
                    [_grp, _targetPos] spawn VCC_fnc_unitDismiss;
                } else {
                    [_grp] spawn VCC_fnc_unitDismiss;
                };
            };
        } else {
            // DAYTIME
            _grp setVariable ["VCC_onNightWatch", nil, true];
            
            if (_grp getVariable ["VCC_isDismissed", false]) then {
                [_grp] spawn VCC_fnc_unitArmUp;
            } else {
                if (_atObjective) then {
                    // Use objective-based patrolling
                    [_grp, _targetObj, 150] spawn VCC_fnc_patrolObjective;
                } else {
                    // Standard A-Life: Find nearest town/road and patrol
                    private _task = if (_type == "VEHICLE") then {"PATROL_ROAD"} else {"PATROL_AREA"};
                    [_grp, _task] call VCC_fnc_setRoutineOrder;
                };
            };
        };
    };

    // --- 2. INSURGENT FORCES (INDEPENDENT) ---
    if (_side == resistance) exitWith {
        if (_isDowntime) then {
            if (VCC_DEBUG_ALIFE) then { _leader sideChat format ["DEBUG: %1 Stalking.", groupId _grp]; };
            [_grp, "STALK"] call VCC_fnc_setRoutineOrder;
        } else {
            if (VCC_DEBUG_ALIFE) then { _leader sideChat format ["DEBUG: %1 Blending in.", groupId _grp]; };
            [_grp, "GARRISON"] call VCC_fnc_setRoutineOrder;
        };
    };

    // --- 3. CIVILIAN LOGIC ---
    if (_side == civilian) exitWith {
        if (_isDowntime) then {
             if (VCC_DEBUG_ALIFE) then { _leader sideChat format ["DEBUG: %1 going home.", groupId _grp]; };
             [_grp] spawn VCC_fnc_unitDismiss;
        } else {
             if (VCC_DEBUG_ALIFE) then { _leader sideChat format ["DEBUG: %1 wandering.", groupId _grp]; };
             [_grp, "PATROL_AREA"] call VCC_fnc_setRoutineOrder;
        };
    };
};



// --- Updated VCC_fnc_setRoutineOrder ---
VCC_fnc_setRoutineOrder = {
    params ["_grp", "_task"];
    if (isNull _grp) exitWith {};

    // --- HARD GUARD ---
    // If already garrisoned or currently executing the Garrison command, DO NOT interrupt.
    if (_grp getVariable ["VCC_isGarrisoned", false] || (_grp getVariable ["VCC_Order", ""] == "GARRISON")) exitWith {};
    
    private _leader = leader _grp;
    private _currentOrder = _grp getVariable ["VCC_Order", "IDLE"];
    private _priorityOrders = ["PUSH", "RETALIATION", "MISSION", "COMBAT", "DEFEND_FOB", "STALK", "GARRISON", "ROUTINE"];
    
    if (_currentOrder in _priorityOrders) exitWith {
        if (VCC_DEBUG_ALIFE) then { 
            diag_log format ["VCC A-Life: Group %1 is busy (%2). Aborting routine change.", _grp, _currentOrder]; 
        };
    };
    
    // Set the state BEFORE spawning the sub-functions to lock the group
    _grp setVariable ["VCC_Order", "ROUTINE", true];
    _grp setVariable ["VCC_AlifeTask", _task, true]; 

    switch (_task) do {
        case "GARRISON": {
            private _town = [_grp] call VCC_fnc_findNearestTown;
            if (!isNil "_town") then {
                [_grp, (locationPosition _town)] spawn VCC_fnc_garrisonGroup;
            } else {
                _grp setVariable ["VCC_Order", "IDLE", true];
            };
        };
        case "PATROL_AREA": {
            private _town = [_grp] call VCC_fnc_findNearestTown;
            if (!isNil "_town") then {
                [_grp, (locationPosition _town), 150] spawn VCC_fnc_patrolGroup;
            } else {
                _grp setVariable ["VCC_Order", "IDLE", true];
            };
        };
        case "OFF_DUTY": { [_grp] spawn VCC_fnc_unitDismiss; };
        case "SLEEP": { [_grp] spawn VCC_fnc_unitDismiss; };
        default { _grp setVariable ["VCC_Order", "IDLE", true]; };
    }; 
};

VCC_fnc_patrolGroup = {
    params ["_grp", "_pos", ["_radius", 250]];
    if (isNull _grp) exitWith {};

    [_grp] call VCC_fnc_clearWaypoints;

    for "_i" from 0 to 3 do {
        private _wpPos = [_pos, 20, _radius, 3, 0, 20, 0] call BIS_fnc_findSafePos;
        private _wp = _grp addWaypoint [_wpPos, 0];
        _wp setWaypointType "MOVE";
        _wp setWaypointBehaviour "SAFE";
        _wp setWaypointSpeed "LIMITED";
        _wp setWaypointFormation "STAG COLUMN";
        _wp setWaypointTimeout [10, 30, 60]; 
    };

    private _cycle = _grp addWaypoint [_pos, 0];
    _cycle setWaypointType "CYCLE";
};

// --- 4. OFF-DUTY & PARKING LOGIC ---
VCC_fnc_unitDismiss = {
    params ["_grp"];
    if (_grp getVariable ["VCC_isDismissed", false] || _grp getVariable ["VCC_Order", ""] == "PARKING") exitWith {};
    
    private _leader = leader _grp;
    private _zones = allMapMarkers select {
        private _m = _x; 
        (VCC_ALIFE_TOWN_TYPES findIf { _m select [0, count _x] == _x } != -1)
    };
    
    if (count _zones == 0) exitWith { _grp setVariable ["VCC_Order", "IDLE"]; };
    private _nearestZone = [_zones, _leader] call BIS_fnc_nearestPosition;
    private _zPos = getMarkerPos _nearestZone;

    if (vehicle _leader != _leader) exitWith { [_grp, _zPos] spawn VCC_fnc_parkVehicle; };

    _grp setVariable ["VCC_isDismissed", true, true];
    _grp setVariable ["VCC_Order", "OFF_DUTY", true];

    [_grp] call VCC_fnc_clearWaypoints;
    private _wp = _grp addWaypoint [_zPos, 20];
    _wp setWaypointBehaviour "SAFE";
    _wp setWaypointSpeed "LIMITED";

    [_grp, _zPos] spawn {
        params ["_grp", "_zPos"];
        waitUntil { sleep 5; (leader _grp distance _zPos < 50) || !(alive leader _grp) };

        if (_grp getVariable ["VCC_Order", ""] == "OFF_DUTY") then {
            {
                private _unit = _x;
                if (VCC_ALIFE_STRIP_GEAR) then {
                    _unit setVariable ["VCC_SavedBackpack", backpack _unit];
                    _unit setVariable ["VCC_SavedPrimary", primaryWeapon _unit];
                    removeBackpackGlobal _unit;
                    _unit removeWeaponGlobal (primaryWeapon _unit);
                };
                
                _unit setUnitPos "UP";
                _unit setBehaviour "SAFE";
                
                [_unit, _zPos] spawn {
                    params ["_u", "_p"];
                    while {(_u getVariable ["VCC_isDismissed", false]) && alive _u} do {
                        private _hour = date select 3;
                        private _isSleepTime = (_hour >= VCC_ALIFE_SLEEP_START && _hour < VCC_ALIFE_SLEEP_END);
                        
                        if (_isSleepTime) then {
                            private _house = nearestObject [_u, "House"];
                            private _bPos = [_house] call BIS_fnc_buildingPositions;
                            if (count _bPos > 0) then {
                                _u doMove (selectRandom _bPos);
                                sleep 10;
                                _u action ["SitDown", _u]; 
                                _u setUnitPos "DOWN";
                            };
                            private _timeout = time + 300;
                            waitUntil { sleep 2; time > _timeout || !(_u getVariable ["VCC_isDismissed", false]) };
                        } else {
                            _u setUnitPos "UP";
                            private _movePos = [_p, 5, 45, 1, 0, 20, 0] call BIS_fnc_findSafePos;
                            _u doMove _movePos;
                            sleep (60 + random 120);
                        };
                    };
                };
            } forEach (units _grp);
        };
    };
};




VCC_fnc_parkVehicle = {
    params ["_grp", "_zonePos"];
    private _veh = vehicle (leader _grp);
    private _parkPos = [_zonePos, 20, 80, 12, 0, 0.3, 0] call BIS_fnc_findSafePos;
    
    _grp setVariable ["VCC_Order", "PARKING", true];
    [_grp] call VCC_fnc_clearWaypoints;
    private _wp = _grp addWaypoint [_parkPos, 0];
    _wp setWaypointBehaviour "SAFE";

    [_grp, _veh, _parkPos] spawn {
        params ["_grp", "_veh", "_parkPos"];
        waitUntil { sleep 2; (_veh distance _parkPos < 15) || !alive _veh || (behaviour leader _grp == "COMBAT") };

        if (alive _veh && (behaviour leader _grp != "COMBAT")) then {
            _veh engineOn false;
            { moveOut _x; } forEach (units _grp);
            sleep 5;
            [_grp] spawn VCC_fnc_unitDismiss; 
        } else {
            _grp setVariable ["VCC_Order", "IDLE", true];
        };
    };
};

VCC_fnc_unitArmUp = {
    params ["_grp"];
    if !(_grp getVariable ["VCC_isDismissed", false]) exitWith {};
    
    {
        private _unit = _x;
        private _bp = _unit getVariable ["VCC_SavedBackpack", ""];
        private _pw = _unit getVariable ["VCC_SavedPrimary", ""];
        
        if (_bp != "" && backpack _unit == "") then { _unit addBackpackGlobal _bp; };
        if (_pw != "" && primaryWeapon _unit == "") then { _unit addWeaponGlobal _pw; };
        if (primaryWeapon _unit != "" && {count primaryWeaponMagazine _unit == 0}) then {
            _unit addPrimaryWeaponItem ((getArray (configFile >> "CfgWeapons" >> _pw >> "magazines")) select 0);
        };
        _unit setUnitPos "AUTO";
    } forEach (units _grp);
    
    _grp setVariable ["VCC_isDismissed", false, true]; 
    
    // FIX: Only return to IDLE if they were previously OFF_DUTY. 
    // If they are GARRISONING, keep the GARRISON order active!
    if ((_grp getVariable ["VCC_Order", ""]) == "OFF_DUTY") then {
        _grp setVariable ["VCC_Order", "IDLE", true];
    };
};