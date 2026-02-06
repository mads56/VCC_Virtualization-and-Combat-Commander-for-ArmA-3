/*
VCC Hideout & Urban Insurgency System
File: VCC_hideoutSystem.sqf

Handles:
- Dynamic Hideout Generation (Urban Focused) with Area Blacklisting
- Civilian Radicalization (Sleeper & Patrol Logic)
- Informant System (Lookouts spotting players)
- Last Stand Reinforcement Logic
- Hearts and Minds (Global Heat) Management
*/

if (!isServer) exitWith {};

diag_log "VCC DEBUG: Hideout & Coin System Loading...";

// --- 0. GLOBAL DEFINITIONS (Ensuring colors exist for external scripts) ---
if (isNil "VCC_COLOR_WEST") then { VCC_COLOR_WEST = [0, 0.3, 0.6, 1]; };
if (isNil "VCC_COLOR_EAST") then { VCC_COLOR_EAST = [0.5, 0, 0, 1]; };
if (isNil "VCC_COLOR_RESISTANCE") then { VCC_COLOR_RESISTANCE = [0, 0.5, 0, 1]; };
if (isNil "VCC_COLOR_CIVILIAN") then { VCC_COLOR_CIVILIAN = [0.4, 0, 0.5, 1]; };

// --- 1. CONFIGURATION & FALLBACKS ---
private _conf = [
    ["VCC_HIDEOUT_OBJECT", "Box_FIA_Ammo_F"],
    ["VCC_INSURGENT_SIDE", resistance],
    ["VCC_HIDEOUT_FLAG", "Flag_Syndikat_F"],
    ["VCC_INSURGENT_CLASSES", ["I_G_Soldier_F", "I_G_Soldier_AR_F", "I_G_Soldier_GL_F", "I_G_Soldier_LAT_F"]],
    ["VCC_HIDEOUT_DYNAMIC_COUNT", 17],
    ["VCC_HEARTS_AND_MINDS", 0.2],        // Global heat (0 to 1)
    ["VCC_SLEEPER_ACTIVATION_DIST", 250], // Dist to West for sleeper conversion
    ["VCC_HIDEOUT_RADAR_RANGE", 400],     // Dist to hideout that doubles sleeper chance
    ["VCC_HIDEOUT_BLACKLIST_PREFIX", "VCC_Hideout_Blacklist_"] // Markers starting with this prevent spawning
];

// Safety: Prevent multiple event handlers if script is re-run
if (isNil "VCC_EH_Killed_Added") then {
    VCC_EH_Killed_Added = true;
    addMissionEventHandler ["EntityKilled", {
        params ["_killed", "_killer"];
        if (_killed isKindOf "Man" && {side (group _killed) == civilian} && !isPlayer _killed) then {
            private _heat = missionNamespace getVariable ["VCC_HEARTS_AND_MINDS", 0.3];
            missionNamespace setVariable ["VCC_HEARTS_AND_MINDS", (_heat + 0.08) min 1, true];
        };
    }];
};

{
    if (isNil (_x select 0)) then { missionNamespace setVariable [_x select 0, _x select 1]; };
} forEach _conf;

// --- 2. CORE UTILITY FUNCTIONS ---

VCC_fnc_isConventionalForceNearby = {
    params ["_pos", ["_dist", 150]];
    private _nearUnits = _pos nearEntities ["Man", _dist];
    ({(side _x == west || side _x == east) && !isPlayer _x} count _nearUnits) > 0
};

VCC_fnc_isPosBlacklisted = {
    params ["_pos"];
    private _isBlacklisted = false;
    {
        if (_x find (missionNamespace getVariable ["VCC_HIDEOUT_BLACKLIST_PREFIX", "VCC_Hideout_Blacklist_"]) == 0) then {
            if (_pos inArea _x) exitWith { _isBlacklisted = true; };
        };
    } forEach allMapMarkers;
    _isBlacklisted
};

VCC_fnc_setHarassingState = {
    params ["_grp", "_state"];
    _grp setVariable ["VCC_isHarassing", _state, true];
    _grp setVariable ["VCC_IsCached", false, true];
};

// --- 3. SLEEPER & INFORMANT LOGIC ---

VCC_fnc_registerSleeper = {
    params ["_unit"];
    if (isNull _unit || !alive _unit || isPlayer _unit || !isNil {_unit getVariable "VCC_isSleeper"}) exitWith {};

    private _baseChance = missionNamespace getVariable ["VCC_HEARTS_AND_MINDS", 0.3];
    private _nearbyHideouts = (nearestObjects [_unit, ["House"], VCC_HIDEOUT_RADAR_RANGE]) select { _x getVariable ["VCC_isHideout", false] };

    if (count _nearbyHideouts > 0) then { _baseChance = (_baseChance * 2) min 0.95; };

    if (random 1 < _baseChance) then {
        _unit setVariable ["VCC_isSleeper", true, true];
    } else {
        _unit setVariable ["VCC_isSleeper", false, true];
    };
};

VCC_fnc_activateSleeper = {
    params ["_unit"];
    if (isNull _unit || isPlayer _unit) exitWith {};

    private _pos = getPosATL _unit;
    private _grp = createGroup [VCC_INSURGENT_SIDE, true];
    private _new = _grp createUnit [selectRandom VCC_INSURGENT_CLASSES, _pos, [], 0, "NONE"];
    
    _new setVariable ["VCC_spawnedByCoin", true, true];
    deleteVehicle _unit;

    private _targets = allUnits select {side _x == west && _x distance _new < 1000 && !isPlayer _x};
    if (count _targets > 0) then {
        private _wp = _grp addWaypoint [getPosATL (selectRandom _targets), 0];
        _wp setWaypointType "SAD";
        _grp setBehaviour "COMBAT";
    };
};

// --- 4. REINFORCEMENT & LAST STAND ---

VCC_fnc_hideoutLastStand = {
    params ["_cache"];
    private _bldg = _cache getVariable ["VCC_myBuilding", objNull];
    if (isNull _bldg) exitWith {};
    
    if (_bldg getVariable ["VCC_LastStandActive", false]) exitWith {};
    _bldg setVariable ["VCC_LastStandActive", true, true];

    private _center = getPosATL _bldg;
    for "_i" from 1 to 2 do {
        private _spawnPos = [_center, 200, 400, 3, 0, 20, 0] call BIS_fnc_findSafePos;
        private _grp = [_spawnPos, VCC_INSURGENT_SIDE, VCC_INSURGENT_CLASSES] call BIS_fnc_spawnGroup;
        { _x setVariable ["VCC_spawnedByCoin", true, true]; } forEach units _grp;
        private _wp = _grp addWaypoint [_center, 0];
        _wp setWaypointType "SAD";
    };
};

VCC_fnc_respawnGuardGroup = {
    params ["_building", "_cache"];
    sleep 300;
    if (isNull _building || isNull _cache || !alive _cache) exitWith {};
    if ([getPosATL _building, 50] call VCC_fnc_isConventionalForceNearby) exitWith {};

    private _flag = _building getVariable ["VCC_hideoutFlag", objNull];
    if (isNull _flag || !alive _flag) exitWith {};

    private _grp = createGroup [VCC_INSURGENT_SIDE, true];
    _grp setVariable ["VCC_Order", "GARRISON", true];
    _grp setVariable ["VCC_assignedBldg", _building, true];
    _grp setVariable ["VCC_assignedCache", _cache, true];

    private _positions = _building buildingPos -1;
    private _guardCount = 2 + (floor random 2);
    for "_i" from 1 to _guardCount do {
        if (count _positions == 0) exitWith {};
        private _uPos = _positions deleteAt (floor random count _positions);
        private _unit = _grp createUnit [selectRandom VCC_INSURGENT_CLASSES, _uPos, [], 0, "CAN_COLLIDE"];
        _unit setPosATL _uPos;
        _unit setVariable ["VCC_spawnedByCoin", true, true];
    };

    [_grp, false] call VCC_fnc_setHarassingState;

    _grp addEventHandler ["Empty", {
        params ["_grp"];
        [_grp getVariable ["VCC_assignedBldg", objNull], _grp getVariable ["VCC_assignedCache", objNull]] spawn VCC_fnc_respawnGuardGroup;
        deleteGroup _grp;
    }];
};

// --- 5. RADICALIZATION PATROL ---

VCC_fnc_spawnRandomInsurgentPatrol = {
    params ["_hideoutBuilding"];
    if (isNull _hideoutBuilding) exitWith {};

    private _maxPop = missionNamespace getVariable ["VCC_CIV_MAX_ACTIVE", 60];
    private _currentPop = {alive _x && (_x getVariable ["VCC_spawnedByCoin", false])} count allUnits;
    
    if (_currentPop >= _maxPop) exitWith {};

    private _nearbyCivs = (getPosATL _hideoutBuilding) nearEntities ["Man", 400] select {
        side _x == civilian && 
        (_x getVariable ["VCC_spawnedByCoin", false]) && 
        !isPlayer _x
    };
    
    if (count _nearbyCivs < 3) exitWith {};

    private _radicalGroup = createGroup [civilian, true];
    private _count = (count _nearbyCivs) min 4;
    for "_i" from 0 to (_count - 1) do { [_nearbyCivs select _i] joinSilent _radicalGroup; };

    _radicalGroup setBehaviour "AWARE";
    private _wpMove = _radicalGroup addWaypoint [getPosATL _hideoutBuilding, 0];
    _wpMove setWaypointType "MOVE";
    _wpMove setWaypointCompletionRadius 10;

    [_radicalGroup, _hideoutBuilding] spawn {
        params ["_grp", "_bldg"];
        private _timeout = time + 300;
        waitUntil { sleep 2; (leader _grp distance _bldg < 15) || (count units _grp == 0) || (time > _timeout) };
        if (count units _grp == 0 || time > _timeout) exitWith { if (time > _timeout) then { deleteGroup _grp; }; };

        private _insurgentGrp = createGroup [VCC_INSURGENT_SIDE, true];
        {
            private _uPos = getPosATL _x;
            private _type = typeOf _x;
            deleteVehicle _x;
            private _newUnit = _insurgentGrp createUnit [selectRandom VCC_INSURGENT_CLASSES, _uPos, [], 0, "CAN_COLLIDE"];
            _newUnit setVariable ["VCC_isTemporaryPatrol", true, true];
            _newUnit setVariable ["VCC_originalCivClass", _type, true];
            _newUnit setVariable ["VCC_spawnedByCoin", true, true];
        } forEach (units _grp);

        private _center = getPosATL _bldg;
        for "_i" from 1 to 3 do {
            private _p = [_center, 200, 600, 3, 0, 20, 0] call BIS_fnc_findSafePos;
            private _wp = _insurgentGrp addWaypoint [_p, 0];
            _wp setWaypointType "MOVE";
            _wp setWaypointBehaviour "SAFE";
        };
        _insurgentGrp addWaypoint [_center, 0] setWaypointType "CYCLE";

        sleep 120; 
        while {count waypoints _insurgentGrp > 0} do { deleteWaypoint [_insurgentGrp, 0]; };
        private _return = _insurgentGrp addWaypoint [_center, 10];
        _return setWaypointStatements ["true", "this setVariable ['VCC_ReadyToRevert', true, true];"];

        waitUntil { sleep 5; (leader _insurgentGrp getVariable ["VCC_ReadyToRevert", false]) || (count units _insurgentGrp == 0) };
        
        if (count units _insurgentGrp > 0) then {
            private _disperseGrp = createGroup [civilian, true];
            {
                private _p = getPosATL _x;
                private _civClass = _x getVariable ["VCC_originalCivClass", "C_Man_1"];
                deleteVehicle _x;
                private _civ = _disperseGrp createUnit [_civClass, _p, [], 0, "CAN_COLLIDE"];
                _civ setVariable ["VCC_spawnedByCoin", true, true];
            } forEach (units _insurgentGrp);
            _disperseGrp setBehaviour "SAFE";
            _disperseGrp move ([_center, 400, 800, 3, 0, 20, 0] call BIS_fnc_findSafePos);
        };
    };
};

// --- 6. DYNAMIC GENERATION & HIDEOUT SETUP ---

VCC_fnc_generateDynamicHideouts = {
    params ["_count"];
    private _attempts = 0;
    private _created = 0;

    while {_created < _count && _attempts < (_count * 3)} do {
        _attempts = _attempts + 1;
        private _potentialPos = [getMarkerPos "BattleSpace", 0, 5000, 10, 0, 0.2, 0] call BIS_fnc_findSafePos;
        
        if ([_potentialPos] call VCC_fnc_isPosBlacklisted) then { continue; };

        private _buildings = nearestObjects [_potentialPos, ["House"], 300] select { 
            count (_x buildingPos -1) > 3 && 
            !(_x getVariable ["VCC_isHideout", false]) &&
            !([getPosATL _x] call VCC_fnc_isPosBlacklisted)
        };
        
        if (count _buildings > 0) then {
            private _targetBldg = selectRandom _buildings;
            private _cachePos = selectRandom (_targetBldg buildingPos -1);
            private _cache = createVehicle [VCC_HIDEOUT_OBJECT, _cachePos, [], 0, "CAN_COLLIDE"];
            [_cache, _targetBldg] call VCC_fnc_setupHideoutLogic;
            _created = _created + 1;
        };
    };
};

VCC_fnc_setupHideoutLogic = {
    params ["_cache", "_building"];
    if (isNull _cache || isNull _building) exitWith {};

    _building setVariable ["VCC_isHideout", true, true];
    _cache setVariable ["VCC_myBuilding", _building, true];

    // --- NEW FLAG POSITIONING LOGIC ---
    private _bBox = boundingBoxReal _building;
    private _zMax = (_bBox select 1) select 2; 
    // This translates the very top-center of the model into map coordinates
    private _flagPos = _building modelToWorld [0, 0, _zMax - 0.5]; 
    
    private _flag = createVehicle [VCC_HIDEOUT_FLAG, _flagPos, [], 0, "CAN_COLLIDE"];
    _flag setPosWorld (getPosWorld _flag); // Snap it exactly to the calculated height
    _flag enableSimulationGlobal true;    // Stop it from floating away or falling
    _building setVariable ["VCC_hideoutFlag", _flag, true];
    // ----------------------------------

    private _grp = createGroup [VCC_INSURGENT_SIDE, true];
    _grp setVariable ["VCC_Order", "GARRISON", true];
    _grp setVariable ["VCC_assignedBldg", _building, true];
    _grp setVariable ["VCC_assignedCache", _cache, true];

    private _positions = _building buildingPos -1;
    private _guardCount = 2 + (floor random 2);
    for "_i" from 1 to _guardCount do {
        if (count _positions == 0) exitWith {};
        private _uPos = _positions deleteAt (floor random count _positions);
        private _unit = _grp createUnit [selectRandom VCC_INSURGENT_CLASSES, _uPos, [], 0, "CAN_COLLIDE"];
        _unit setPosATL _uPos;
        _unit setVariable ["VCC_spawnedByCoin", true, true];
    };

    [_grp, false] call VCC_fnc_setHarassingState;

    _grp addEventHandler ["Empty", {
        params ["_grp"];
        [_grp getVariable ["VCC_assignedBldg", objNull], _grp getVariable ["VCC_assignedCache", objNull]] spawn VCC_fnc_respawnGuardGroup;
        deleteGroup _grp;
    }];

    _cache addEventHandler ["Killed", {
        params ["_cache"];
        private _bldg = _cache getVariable ["VCC_myBuilding", objNull];
        if (!isNull _bldg) then {
            private _flag = _bldg getVariable ["VCC_hideoutFlag", objNull];
            if (!isNull _flag) then { deleteVehicle _flag; };
            _bldg setVariable ["VCC_isHideout", false, true];
            [_bldg] spawn VCC_fnc_spawnRandomInsurgentPatrol;
        };
    }];

    _cache addEventHandler ["HandleDamage", {
        params ["_unit", "_selection", "_damage", "_source"];
        if (isPlayer _source && _damage > 0.1) then {
            [_unit] spawn { params ["_u"]; sleep 1; [_u] call VCC_fnc_hideoutLastStand; };
            _unit removeEventHandler ["HandleDamage", _thisEventHandler];
        };
        _damage
    }];
};

// --- 7. INITIALIZATION & MAIN SYSTEM LOOP ---

[] spawn {
    // CRITICAL: Wait for function definitions to avoid "Undefined variable" error
    waitUntil { !isNil "VCC_fnc_registerSleeper" && !isNil "VCC_fnc_setupHideoutLogic" };
    waitUntil { time > 5 };

    private _totalDesired = missionNamespace getVariable ["VCC_HIDEOUT_DYNAMIC_COUNT", 8];
    private _placedCaches = allMissionObjects VCC_HIDEOUT_OBJECT;
    {
        private _bldg = nearestBuilding _x;
        if (!([getPosATL _x] call VCC_fnc_isPosBlacklisted)) then {
            if (_x distance _bldg < 30) then { [_x, _bldg] call VCC_fnc_setupHideoutLogic; };
        };
    } forEach _placedCaches;

    private _remaining = (_totalDesired - (count _placedCaches)) max 0;
    if (_remaining > 0) then { [_remaining] call VCC_fnc_generateDynamicHideouts; };

    while {true} do {
        if (!isNil "VCC_TERMINATE_OLD_LOOP" && {VCC_TERMINATE_OLD_LOOP}) exitWith {};
        private _heat = missionNamespace getVariable ["VCC_HEARTS_AND_MINDS", 0.3];
        private _managedUnits = allUnits select { (_x getVariable ["VCC_spawnedByCoin", false]) && !isPlayer _x };

        {
            private _c = _x;
            if (alive _c) then {
                if (side _c == civilian) then {
                    if (isNil {_c getVariable "VCC_isSleeper"}) then { [_c] call VCC_fnc_registerSleeper; };

                    private _playersToSpot = allPlayers select { side _x != civilian };
                    if (count _playersToSpot > 0) then {
                        private _p = _playersToSpot select 0;
                        if ([_c, "VIEW", _p] checkVisibility [eyePos _c, eyePos _p] > 0.4) then {
                            {
                                private _spottedBy = _p getVariable ["VCC_spottedBySides", []];
                                if !(side _x in _spottedBy) then {
                                    _spottedBy pushBackUnique (side _x); 
                                    _p setVariable ["VCC_spottedBySides", _spottedBy, true];
                                };
                            } forEach (allGroups select { (side _x == east || side _x == resistance) && !(_x getVariable ["VCC_IsCached", false]) });
                        };
                    };

                    if (_c getVariable ["VCC_isSleeper", false] && {!(_c getVariable ["VCC_activated", false])}) then {
                        private _nearW = allUnits select { _x distance _c < VCC_SLEEPER_ACTIVATION_DIST && (side _x == west || side _x == east) && !isPlayer _x };
                        if (count _nearW > 0) then {
                            if ({_x distance _c < 80} count _nearW == 0) then {
                                _c setVariable ["VCC_activated", true, true];
                                [_c] spawn VCC_fnc_activateSleeper;
                            };
                        };
                    };
                };
            };
        } forEach _managedUnits;

        private _active = allMissionObjects VCC_HIDEOUT_OBJECT select {alive _x};
        if (count _active < _totalDesired) then { [1] call VCC_fnc_generateDynamicHideouts; };

        if (count _active > 0 && {random 1 < (_heat * 0.4)}) then {
            private _target = selectRandom _active;
            private _bldg = _target getVariable ["VCC_myBuilding", objNull];
            if (!isNull _bldg) then { [_bldg] spawn VCC_fnc_spawnRandomInsurgentPatrol; };
        };

        sleep 15;
    };
};