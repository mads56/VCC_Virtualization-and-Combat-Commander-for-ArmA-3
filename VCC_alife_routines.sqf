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
    // Use createMarker (Global) instead of createMarkerLocal
    if (getMarkerColor _mkrName == "") then {
        private _m = createMarker [_mkrName, getPosATL (leader _grp)];
        _m setMarkerType "mil_triangle";
        _m setMarkerSize [0.5, 0.5];
    };

    [_grp, _mkrName] spawn {
        params ["_grp", "_mkr"];
        while {VCC_DEBUG_ALIFE && !isNull _grp} do {
            _mkr setMarkerPos (getPosATL (leader _grp));
            _mkr setMarkerText format ["%1: %2", groupId _grp, _grp getVariable ["VCC_Order", "IDLE"]];
            private _color = switch (side _grp) do {
                case west: {"ColorBlue"};
                case east: {"ColorRed"};
                case resistance: {"ColorGreen"};
                default {"ColorWhite"};
            };
            _mkr setMarkerColor _color;
            sleep 4; // High sleep to prevent network lag
        };
        deleteMarker _mkr;
    };
};

// --- 3. CORE ROUTINE LOGIC ---
VCC_fnc_getDailyRoutine = {
    params ["_grp"];
    
    // Start Debug Marker
    if (VCC_DEBUG_ALIFE) then { [_grp] call VCC_fnc_debugMarker; };

    private _leader = leader _grp;
    if (isNull _leader) exitWith {}; // Safety check: No leader, no routine.

    private _type = if (vehicle _leader != _leader) then {"VEHICLE"} else {"INFANTRY"};
    private _side = side _grp;
    private _hour = date select 3;
    private _isDowntime = (_hour >= VCC_ALIFE_DOWNTIME_START || _hour < VCC_ALIFE_DOWNTIME_END);

    // --- 1. CONVENTIONAL FORCES (WEST & EAST) ---
    if (_side == west || _side == east) exitWith {
        if (_isDowntime) then {
            private _isOnWatch = _grp getVariable ["VCC_onNightWatch", nil];
            if (isNil "_isOnWatch") then {
                _isOnWatch = (random 1 < VCC_ALIFE_WATCH_CHANCE);
                _grp setVariable ["VCC_onNightWatch", _isOnWatch, true];
            };

            if (_isOnWatch) then {
                if (VCC_DEBUG_ALIFE) then { _leader sideChat format ["DEBUG: %1 on Night Watch.", groupId _grp]; };
                [_grp, "GARRISON"] call VCC_fnc_setRoutineOrder;
            } else {
                if (VCC_DEBUG_ALIFE) then { _leader sideChat format ["DEBUG: %1 is Off-Duty.", groupId _grp]; };
                [_grp] spawn VCC_fnc_unitDismiss;
            };
        } else {
            _grp setVariable ["VCC_onNightWatch", nil, true];
            if (_grp getVariable ["VCC_isDismissed", false]) then {
                if (VCC_DEBUG_ALIFE) then { _leader sideChat format ["DEBUG: %1 arming for day shift.", groupId _grp]; };
                [_grp] spawn VCC_fnc_unitArmUp;
            } else {
                private _task = if (_type == "VEHICLE") then {"PATROL_ROAD"} else {"PATROL_AREA"};
                if (VCC_DEBUG_ALIFE) then { _leader sideChat format ["DEBUG: %1 starting %2.", groupId _grp, _task]; };
                [_grp, _task] call VCC_fnc_setRoutineOrder;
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

VCC_fnc_setRoutineOrder = {
    params ["_grp", "_task"];
    private _leader = leader _grp;
    if (isNull _leader) exitWith {};
    private _pos = getPosATL _leader;
    
    // Safety: If they are in a high-priority combat state, don't overwrite it with A-Life
    private _currentOrder = _grp getVariable ["VCC_Order", "IDLE"];
    if (_currentOrder in ["PUSH", "RETALIATION", "MISSION", "COMBAT"]) exitWith {};
    
    // Set to ROUTINE so the Main Loop knows we are processing them
    _grp setVariable ["VCC_Order", "ROUTINE", true];

    switch (_task) do {
        case "GARRISON": { 
            [_grp, _pos] spawn VCC_fnc_garrisonGroup; 
            // Garrison groups stay in ROUTINE until the objective is lost
        };
        
        case "PATROL_AREA": { 
            [_grp, _pos, 500] spawn {
                params ["_g", "_p", "_r"];
                [_g, _p, _r] call VCC_fnc_patrolGroup;
                sleep 300; // Let them patrol for 5 mins
                _g setVariable ["VCC_Order", "IDLE", true]; // Reset so Main Loop re-checks time
            };
        };

        case "STALK": { 
            [_grp] call VCC_fnc_insurgentTask_Stalk; 
            // Stalking logic usually manages its own reset
        };

        case "PATROL_ROAD": {
            private _roads = _pos nearRoads 1000;
            private _target = if (count _roads > 0) then {getPosATL (selectRandom _roads)} else {_pos};
            [_grp, _target, 1000] spawn {
                params ["_g", "_t", "_r"];
                [_g, _t, _r] call VCC_fnc_patrolGroup;
                sleep 600; // Vehicles patrol longer
                _g setVariable ["VCC_Order", "IDLE", true];
            };
        };
        
        default {
            _grp setVariable ["VCC_Order", "IDLE", true];
        };
    };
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
        // Restore gear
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
    _grp setVariable ["VCC_Order", "IDLE", true]; // <--- THIS is what lets the Main Loop see them again
    
    if (VCC_DEBUG_ALIFE) then { (leader _grp) sideChat "DEBUG: Unit armed up and returning to IDLE pool."; };
};