/*
VCC Strategic Loop - Unified Combat System (Victory & COIN + Aggression Update)
Combined Features:
- Hybrid LOD: Visual direction check for units 800m-2000m.
- Garrison System: AI will occupy buildings to defend points.
- Aggressive Insurgents: Hit & Run, Harassment, and Stalking missions.
- Retaliatory Logic: Conventional forces react to player presence.
- Tactical FX: Virtual tracers and SITREPs for off-screen combat.
- Performance: 800m Hard-Sim with 120-unit active budget.
- Missing Features Restored: Virtual Combat, Artillery, CAS, and Medical/Casualty simulation.
*/
if (isServer) then {
    // Kill any existing loops from previous runs
    VCC_TERMINATE_OLD_LOOP = true; 
    sleep 6;
    VCC_TERMINATE_OLD_LOOP = false;

    // Clean up persistent locations
    if (!isNil "VCC_Objective_Locs") then {
        { deleteLocation _x } forEach VCC_Objective_Locs;
    };
};

if (!isServer) exitWith {};

// --- 1. CONFIGURATION & INITIALIZATION ---
private _conf = [
    // --- Performance & Distances ---
    ["VCC_CACHE_DISTANCE", 2000],          // Distance at which units are completely hidden
    ["VCC_CHECK_INTERVAL", 4],             // Loop frequency in seconds
    ["VCC_ENGAGE_DISTANCE", 400],          // General AI engagement range
    ["VCC_FORCED_SIM_DISTANCE", 500],      // Distance for full physics/AI simulation
    ["VCC_MAX_ACTIVE_UNITS", 100],         // Soft cap for active simulation
    
    // --- Logistics & Base Building ---
    ["VCC_BASE_SUPPLY_MARKER", "MainBase_Supply_Marker_"],
    ["VCC_AI_CONSTRUCTION_COOLDOWN", 600], // Time between AI logi runs
    ["VCC_LOGI_TRUCK_CLASS", "O_Truck_03_ammo_F"],
    ["VCC_OBJ_RADIUS", 250],               // Capture radius for sectors
    
    // --- Faction & Victory Logic ---
    ["VCC_VICTORY_SIDE", east],
    ["VCC_INSURGENT_SIDE", resistance],
    ["VCC_HEARTS_AND_MINDS", 0.3],
    
    // --- Virtual Simulation Speeds (km/h) --- 
    ["VCC_SPEED_FOOT", 16],
    ["VCC_SPEED_VEHICLE", 75],

    // --- Support & Combat Configs ---
    ["VCC_ARTY_SHELL", "Sh_82mm_AMOS"],
    ["VCC_ARTY_COUNT_MIN", 3],
    ["VCC_ARTY_COUNT_RAND", 4],
    ["VCC_CAS_LOITER_TIME", 120],
    ["VCC_VIRTUAL_COMBAT_DIST", 500],
    ["VCC_SITREP_COOLDOWN", 120],

    // --- Assets: CAS Planes ---
    ["VCC_CAS_PLANE_WEST", "B_Plane_CAS_01_dynamicLoadout_F"],
    ["VCC_CAS_PLANE_EAST", "O_Plane_CAS_02_dynamicLoadout_F"],
    
    // --- Assets: CAS Helicopters ---
    ["VCC_CAS_HELI_WEST", "B_Heli_Light_01_dynamicLoadout_F"],
    ["VCC_CAS_HELI_EAST", "O_Heli_Light_02_dynamicLoadout_F"],

    // --- UI & Visuals ---
    ["VCC_COLOR_WEST", "ColorBlue"],
    ["VCC_COLOR_EAST", "ColorRed"],
    ["VCC_COLOR_RES", "ColorGreen"],
    ["VCC_COLOR_NEUT", "ColorBlack"],
    ["VCC_TRACER_WEST", "\A3\Data_f\TracerRed.p3d"],
    ["VCC_TRACER_EAST", "\A3\Data_f\TracerGreen.p3d"],
    ["VCC_TRACER_SFX", "Remote_Smooth_Rifle"]
];

VCC_LAST_AI_BUILD_TIME = -600; 

{
    if (isNil (_x select 0)) then { missionNamespace setVariable [_x select 0, _x select 1]; };
} forEach _conf;

VCC_Objective_Locs = [];
VCC_TrackedGroups = []; 
VCC_SortedGroups = [];
VCC_Victory_Achieved = false; 

private _battleSpaceMarker = "BattleSpace";
private _objectiveClass = "mil_objective";

// --- 2. RESTORED SUPPORT & COMBAT FUNCTIONS ---

VCC_fnc_callArty = {
    params ["_pos", "_side"];
    private _count = VCC_ARTY_COUNT_MIN + floor(random VCC_ARTY_COUNT_RAND);
    for "_i" from 1 to _count do {
        private _strikePos = [_pos, 0, 80, 0, 0, 20, 0] call BIS_fnc_findSafePos;
        private _shell = VCC_ARTY_SHELL createVehicle [(_strikePos select 0), (_strikePos select 1), 150];
        _shell setVelocity [0,0,-100];
        sleep (1 + random 3);
    };
};

VCC_fnc_callCAS = {
    params ["_pos", "_side", "_type"];
    private _class = "";
    if (_side == west) then {
        _class = if (_type == "PLANE") then { VCC_CAS_PLANE_WEST } else { VCC_CAS_HELI_WEST };
    } else {
        _class = if (_type == "PLANE") then { VCC_CAS_PLANE_EAST } else { VCC_CAS_HELI_EAST };
    };
    
    private _spawnPos = _pos getPos [2000, random 360];
    private _vehArr = [[_spawnPos select 0, _spawnPos select 1, 300], 0, _class, _side] call BIS_fnc_spawnVehicle;
    private _veh = _vehArr select 0;
    private _grp = _vehArr select 2;
    _grp deleteGroupWhenEmpty true;
    _grp setVariable ["VCC_Ignore", true, true]; 
    
    private _wp = _grp addWaypoint [_pos, 0];
    _wp setWaypointType "SAD";
    _wp setWaypointSpeed "FULL";
    
    [_grp, _pos] spawn {
        params ["_grp", "_pos"];
        sleep VCC_CAS_LOITER_TIME; 
        { deleteVehicle _x } forEach (units _grp + [vehicle leader _grp]);
    };
};

VCC_fnc_handleVirtualCombat = {
    params ["_grp"];
    if !(_grp getVariable ["VCC_IsCached", false]) exitWith {};
    
    private _leader = leader _grp;
    private _nearEnemies = VCC_TrackedGroups select {
        side _x != side _grp && 
        {side _x != civilian} && 
        {(leader _x distance _leader) < VCC_VIRTUAL_COMBAT_DIST}
    };

    if (count _nearEnemies > 0) then {
        private _enemy = selectRandom _nearEnemies;
        [_leader getPos [5, random 360], side _grp] call VCC_fnc_triggerTracerModule;
        [_grp, getPosATL _leader] call VCC_fnc_sendSITREP;
        [_grp, 1, _enemy] call VCC_fnc_applyCasualties;
        [_enemy, 1, _grp] call VCC_fnc_applyCasualties;
    };
};

// --- 3. CORE UTILITY & FX FUNCTIONS ---

VCC_fnc_checkLODVision = {
    params ["_grp", "_players"];
    private _leader = leader _grp;
    private _visible = false;
    {
        private _dirTo = _x getRelDir _leader;
        if ((_dirTo < 65 || _dirTo > 295) && (_x distance _leader < 1200)) exitWith { _visible = true; };
    } forEach _players;
    _visible
};

VCC_fnc_getAirLimits = {
    params ["_veh"];
    if (_veh isKindOf "Plane") exitWith { 450 };
    if (_veh isKindOf "Helicopter") exitWith { 280 };
    999
};

VCC_fnc_registerGroup = { 
    params ["_grp"];
    if (isNull _grp) exitWith {};

    VCC_TrackedGroups pushBackUnique _grp;

    // --- THE FIX: DEFAULT TO DISMISSED ---
    // If they are brand new, we assume they are "Off-Duty" in garrison/spawn
    if (isNil {_grp getVariable "VCC_isDismissed"}) then { 
        _grp setVariable ["VCC_isDismissed", false, true]; 
    };
    
    // Ensure they have the basic VCC state variables
    if (isNil {_grp getVariable "VCC_Order"}) then { _grp setVariable ["VCC_Order", "IDLE", true]; };
    if (isNil {_grp getVariable "VCC_LOD_State"}) then { _grp setVariable ["VCC_LOD_State", "NONE", true]; };
    
    _grp setVariable ["VCC_Managed", true];
    _grp setVariable ["VCC_LastOrderTime", time, true];
};


VCC_fnc_clearWaypoints = {
    params ["_grp"];
    if (isNull _grp) exitWith {};
    for "_i" from count (waypoints _grp) - 1 to 0 step -1 do { deleteWaypoint [_grp, _i]; };
};

VCC_fnc_updateSectors = {
    // 1. Validation: Ensure objective list exists and isn't empty
    private _objectives = missionNamespace getVariable ["VCC_Objective_Locs", []];
    if (count _objectives == 0) exitWith {};

    {
        private _loc = _x;
        
        // 2. Extract and Validate Marker Name
        private _marker = _loc getVariable ["VCC_MarkerName", ""];
        
        // Safety: ensure marker is a string and actually exists on the map
        if (typeName _marker == "STRING" && {_marker != ""} && {getMarkerColor _marker != ""}) then {
            
            private _pos = getPos _loc;
            private _currentOwnerColor = getMarkerColor _marker;

            // 3. Count Units in Radius
            private _westCount = 0;
            private _eastCount = 0;
            private _resCount  = 0;

            // Count AI Groups
            {
                if (!isNull _x) then {
                    private _leader = leader _x;
                    if (alive _leader && {(_leader distance _pos) < VCC_OBJ_RADIUS}) then {
                        private _side = side _x;
                        private _c = {alive _x} count (units _x);
                        switch (_side) do {
                            case west: { _westCount = _westCount + _c };
                            case east: { _eastCount = _eastCount + _c };
                            case resistance: { _resCount = _resCount + _c };
                        };
                    };
                };
            } forEach VCC_TrackedGroups;

            // Count Players
            {
                if (alive _x && {(_x distance _pos) < VCC_OBJ_RADIUS}) then {
                    switch (side (group _x)) do {
                        case west: { _westCount = _westCount + 1 };
                        case east: { _eastCount = _eastCount + 1 };
                        case resistance: { _resCount = _resCount + 1 };
                    };
                };
            } forEach allPlayers;

            // 4. Determine Winner
            private _winningSide = sideUnknown;
            private _maxUnits = 0;

            if (_westCount > _eastCount && _westCount > _resCount) then { _winningSide = west; _maxUnits = _westCount; };
            if (_eastCount > _westCount && _eastCount > _resCount) then { _winningSide = east; _maxUnits = _eastCount; };
            if (_resCount > _westCount && _resCount > _eastCount) then { _winningSide = resistance; _maxUnits = _resCount; };

            // 5. Apply Changes (Only if a side clearly dominates)
            if (_winningSide != sideUnknown) then {
                private _targetColor = switch (_winningSide) do {
                    case west: { VCC_COLOR_WEST };
                    case east: { VCC_COLOR_EAST };
                    case resistance: { VCC_COLOR_RES };
                    default { "" };
                };

                // CRITICAL FIX: Explicitly check types before setting color
                if (typeName _targetColor == "STRING" && {_targetColor isNotEqualTo _currentOwnerColor}) then {
                    _marker setMarkerColor _targetColor;
                    
                    private _sideName = switch (_winningSide) do {
                        case west: {"BLUFOR"};
                        case east: {"OPFOR"};
                        case resistance: {"Independent"};
                    };

                    [format ["STRATEGIC: %1 has been captured by %2!", text _loc, _sideName]] remoteExec ["systemChat", 0];
                };
            };
        };
    } forEach _objectives;
};

VCC_fnc_handleLogiDeployment = {
    params ["_truck"];
    if (isNull _truck || !alive _truck) exitWith {};

    [_truck, "HQ", getDir _truck, true] call VCC_fnc_deployFOB;
    sleep 10;_mkr setMarkerText format ["FOB %1", mapGridPosition _pos];
    
    [_truck, "DEFENSE", (getDir _truck) + 90, true] call VCC_fnc_deployFOB;
    sleep 5;

    private _grp = group _truck;
    { deleteVehicle _x } forEach (units _grp);
    deleteVehicle _truck;
};

VCC_fnc_setSimulation = {
    params ["_grp", "_mode"];
    if (isNull _grp) exitWith {};
    
    private _leader = leader _grp;
    private _currentState = _grp getVariable ["VCC_LOD_State", "NONE"];
    
    // Safety check for players
    if ({isPlayer _x} count (units _grp) > 0) then { _mode = "FULL"; };
    
    // COMBAT OVERRIDE
    if (behaviour _leader == "COMBAT" || !isNull (getAttackTarget _leader)) then { 
        _mode = "FULL"; 
    };

    // EXIT if state hasn't changed to prevent reset loops
    if (_mode == _currentState) exitWith {};

    private _units = units _grp select {alive _x};
    private _veh = vehicle _leader;

    switch (_mode) do {
        case "FULL": {
            if (!isNull _veh && {_veh != _leader}) then { 
                _veh hideObjectGlobal false; 
                _veh enableSimulationGlobal true; 
            };

            {
                _x hideObjectGlobal false;
                _x enableSimulationGlobal true;
                _x enableAI "ALL"; 
                _x stop false;
                
                if (vehicle _x == _x) then { 
                    _x setVehiclePosition [_leader, [], 10, "CAN_COLLIDE"]; 
                } else {
                    _x moveInAny (vehicle _x);
                };
            } forEach _units;

            // Flag as NOT cached so Virtual Move ignores this group
            _grp setVariable ["VCC_IsCached", false, true];
        };

        case "LOD": {
            if (!isNull _veh && {_veh != _leader}) then { 
                _veh hideObjectGlobal false; 
                _veh enableSimulationGlobal true; 
            };
            {
                _x enableSimulationGlobal true; 
                if (_x == _leader || isPlayer _x) then {
                    _x hideObjectGlobal false;
                    _x enableAI "ALL"; 
                    _x stop false; // Ensure leader can move naturally
                } else {
                    _x hideObjectGlobal true;
                    _x disableAI "ALL"; 
                };
            } forEach _units;

            // CRITICAL: Disable virtual movement here so leader moves via AI
            _grp setVariable ["VCC_IsCached", false, true];
        };

        case "NONE": {
            if (!isNull _veh && {_veh != _leader}) then { 
                _veh hideObjectGlobal true; 
                _veh enableSimulationGlobal false; // Disable sim entirely in NONE
            };
            {
                if (!isPlayer _x) then {
                    _x hideObjectGlobal true;
                    _x disableAI "ALL"; 
                    _x stop true;
                    if (vehicle _x != _x) then { _x assignAsCargo (vehicle _x); };
                };           
            } forEach _units;

            // Flag as cached so Virtual Move takes control
            _grp setVariable ["VCC_IsCached", true, true];
        };
    };

    _grp setVariable ["VCC_LOD_State", _mode, true];
};

VCC_fnc_triggerTracerModule = {
    params ["_pos", "_side"];
    private _source = "#particlesource" createVehicleLocal _pos;
    // Using a particle source is lighter than a Helipad object
    [_source, _side] spawn {
        params ["_src", "_side"];
        private _sound = if (_side == west) then {"Remote_Smooth_Rifle"} else {"Remote_Smooth_Rifle"};
        _src say3D [_sound, 500];
        sleep 2;
        deleteVehicle _src;
    };
};

VCC_fnc_spawnAILogisticsConvoy = {
    if (!isServer) exitWith {};
    
    private _spawnPos = getMarkerPos VCC_BASE_SUPPLY_MARKER;
    if (_spawnPos isEqualTo [0,0,0]) exitWith { diag_log "VCC Error: Supply Marker not found!"; };

    private _frontlineLocs = VCC_Objective_Locs select { 
        private _mkr = _x getVariable ["VCC_MarkerName", ""];
        (_mkr != "") && {getMarkerColor _mkr == VCC_COLOR_EAST} 
    };
    
    if (count _frontlineLocs == 0) exitWith { diag_log "VCC: No red sectors found for logistics."; };
    
    private _targetLoc = selectRandom _frontlineLocs;
    private _buildPos = [getPos _targetLoc, 150, 400, 10, 0, 0.3, 0] call BIS_fnc_findSafePos;

    private _vehArr = [_spawnPos, 0, VCC_LOGI_TRUCK_CLASS, east] call BIS_fnc_spawnVehicle;
    private _truck = _vehArr select 0;
    private _grp = _vehArr select 2;
    
    _truck setVariable ["VCC_crates_left", 10, true];
    _grp setVariable ["VCC_Ignore", true, true];
    _grp setVariable ["VCC_Order", "LOGISTICS", true];

    private _wp = _grp addWaypoint [_buildPos, 0];
    _wp setWaypointType "MOVE";
    _wp setWaypointBehaviour "SAFE";
    _wp setWaypointCompletionRadius 20;
    
    _wp setWaypointStatements ["true", "[vehicle this] spawn VCC_fnc_handleLogiDeployment"];
    
    VCC_LAST_AI_BUILD_TIME = time;
};

VCC_fnc_sendSITREP = {
    params ["_grp", "_pos"];
    private _lastReport = _grp getVariable ["VCC_lastRadioTime", -VCC_SITREP_COOLDOWN];
    if (time - _lastReport > VCC_SITREP_COOLDOWN) then {
        _grp setVariable ["VCC_lastRadioTime", time];
        private _msg = format ["[SITREP] %1: Contact at Grid %2!", groupId _grp, mapGridPosition _pos];
        { if (side _x == side _grp) then { _msg remoteExec ["systemChat", _x]; }; } forEach allPlayers;
    };
};

VCC_fnc_applyCasualties = {
    params ["_group", "_intensity", ["_attackerGrp", grpNull]];
    private _units = units _group select {alive _x};
    if (count _units == 0) exitWith {};
    private _baseDamage = switch (_intensity) do { case 1: {0.05}; case 2: {0.15}; case 3: {0.4}; default {0}; };
    { _x setDamage ((damage _x) + (_baseDamage * (0.5 + random 1))); } forEach _units;
};
VCC_fnc_virtualMove = {
    params ["_grp"];
    if (isNull _grp) exitWith {};

    // --- ADJUSTED LOGIC ---
    // If not in NONE state (i.e., LOD or FULL), the leader is visible/simulating.
    // We must exit to let the native AI pathfinding handle movement.
    if (_grp getVariable ["VCC_LOD_State", "NONE"] != "NONE") exitWith {};

    private _leader = leader _grp;
    if (!alive _leader || behaviour _leader == "COMBAT") exitWith {}; 

    private _wpPos = waypointPosition [_grp, currentWaypoint _grp];
    // Safety check: Exit if no waypoint or already at destination
    if (_wpPos isEqualTo [0,0,0] || (_leader distance _wpPos < 50)) exitWith {};

    private _veh = vehicle _leader;
    private _isMech = (_veh != _leader);
    private _speed = if (_isMech) then { VCC_SPEED_VEHICLE } else { VCC_SPEED_FOOT };
    private _distPerCycle = ((_speed * 1000) / 3600) * VCC_CHECK_INTERVAL;
    private _dir = _leader getDir _wpPos;

    if (_isMech) then {
        // Move vehicle
        private _newPos = (getPosASL _veh) getPos [_distPerCycle, _dir];
        _veh setPosASL _newPos;
        _veh setVectorDirAndUp [[sin _dir, cos _dir, 0], [0, 0, 1]];
    } else {
        // Move leader
        private _newPos = (getPosASL _leader) getPos [_distPerCycle, _dir];
        _leader setPosASL _newPos;
        
        // Move the squad (only if on foot)
        {
            if (_x != _leader && {vehicle _x == _x}) then {
                _x setPosASL (_newPos vectorAdd [random 5 - 2.5, random 5 - 2.5, 0]);
            };
        } forEach (units _grp);
    };
};

// --- 4. TACTICAL BEHAVIORS ---

VCC_fnc_ungarrisonGroup = {
    params ["_grp"];
    {
        _x enableAI "PATH";
        _x setUnitPos "AUTO";
        _x doFollow (leader _grp);
    } forEach (units _grp);
    _grp setVariable ["VCC_isGarrisoned", false, true];
    _grp setVariable ["VCC_Order", "IDLE", true]; // Now they are ready for new tasks
    
    // Optional: Log it for debugging
    // systemChat format ["Group %1 is exiting garrison!", _grp];
};

VCC_fnc_garrisonGroup = {
    params ["_grp", "_pos"];

    // 1. Exit if already doing this or in combat
    if (_grp getVariable ["VCC_isGarrisoned", false]) exitWith {};
    if (behaviour (leader _grp) == "COMBAT") exitWith {};

    // 2. IMMEDIATELY LOCK the state so the main loop doesn't re-run this
    _grp setVariable ["VCC_Order", "GARRISON", true];

    if (_grp getVariable ["VCC_isDismissed", false]) then { 
        [_grp] spawn VCC_fnc_unitArmUp; 
    };

    private _bldgs = nearestObjects [_pos, ["House", "Building"], 150];
    private _targetBldg = objNull;

    { 
        if (count (_x buildingPos -1) >= count (units _grp) && !(_x getVariable ["VCC_Occupied", false])) exitWith { 
            _targetBldg = _x; 
        }; 
    } forEach _bldgs;

    if (!isNull _targetBldg) then {
        _targetBldg setVariable ["VCC_Occupied", true, true];
        _grp setVariable ["VCC_isGarrisoned", true, true];

        private _positions = _targetBldg buildingPos -1;
        {
            if (count _positions > 0) then {
                private _p = _positions deleteAt (floor random (count _positions));
                _x setPosATL _p; 
                _x setUnitPos "UP"; 
                _x disableAI "PATH";
            };
        } forEach (units _grp);

        // --- WATCHDOG ---
        [_grp, _targetBldg] spawn {
            params ["_grp", "_bldg"];
            waitUntil {
                sleep 5;
                private _isAlive = ({alive _x} count (units _grp)) > 0;
                if (!_isAlive) exitWith { true }; 

                private _underAttack = ({damage _x > 0.1} count (units _grp)) > 0;
                private _enemySide = (leader _grp) call BIS_fnc_enemySides;
                private _enemyClose = count ((leader _grp) nearEntities [["Man", "Car", "Tank"], 60] select {side _x in _enemySide}) > 0;

                _underAttack || _enemyClose || !(_grp getVariable ["VCC_isGarrisoned", false])
            };

            _bldg setVariable ["VCC_Occupied", false, true];
            if (({alive _x} count (units _grp)) > 0) then { [_grp] call VCC_fnc_ungarrisonGroup; };
        };
    } else { 
        [_grp, _pos] spawn VCC_fnc_patrolGroup; 
    };
};

VCC_fnc_patrolGroup = {
    params ["_grp", "_pos", ["_radius", 250]];
    [_grp] call VCC_fnc_clearWaypoints;
    _grp setVariable ["VCC_Order", "PATROL", true];
    for "_i" from 0 to 2 do {
        private _wp = _grp addWaypoint [[_pos, _radius, random 360] call BIS_fnc_relPos, 0];
        _wp setWaypointType "MOVE"; _wp setWaypointBehaviour "SAFE";
    };
    _grp addWaypoint [_pos, 0] setWaypointType "CYCLE";
};

VCC_fnc_patrolObjective = {
    params ["_grp", "_targetObj", ["_radius", 300]];
    if (isNull _grp) exitWith {};

    // Handle both Object and Position array inputs
    private _pos = if (typeName _targetObj == "OBJECT") then {getPos _targetObj} else {_targetObj};
    private _side = side _grp;
    [_grp] call VCC_fnc_clearWaypoints;
    
    _grp setVariable ["VCC_Order", "PATROL", true];

    // --- COIN / INSURGENT LOGIC ---
    if (_side == VCC_INSURGENT_SIDE) exitWith {
        for "_i" from 0 to 3 do {
            private _dist = 150 + (random (_radius - 150));
            private _wpPos = [_pos, _dist, random 360] call BIS_fnc_relPos;
            private _wp = _grp addWaypoint [_wpPos, 0];
            _wp setWaypointType "MOVE";
            _wp setWaypointBehaviour "STEALTH";
            _wp setWaypointSpeed "LIMITED";
            _wp setWaypointTimeout [10, 30, 60];
        };
        _grp addWaypoint [_pos, 0] setWaypointType "CYCLE";
    };

    // --- CONVENTIONAL LOGIC ---
    for "_i" from 0 to 2 do {
        private _wpPos = [_pos, random 100, random 360] call BIS_fnc_relPos;
        private _wp = _grp addWaypoint [_wpPos, 0];
        _wp setWaypointType "MOVE";
        _wp setWaypointBehaviour "SAFE";
        _wp setWaypointSpeed "LIMITED";
    };
    
    private _cycle = _grp addWaypoint [_pos, 0];
    _cycle setWaypointType "CYCLE";
};

// --- 5. COMMANDER STRATEGY (Asymmetric Conventional vs. Insurgent) ---
VCC_fnc_commanderUpdate = {
    params ["_side", "_potentialGroups"];
    private _sideColor = switch (_side) do { case west: {VCC_COLOR_WEST}; case east: {VCC_COLOR_EAST}; case resistance: {VCC_COLOR_RES}; };
    
    private _availableGroups = _potentialGroups select { 
        (!isNull _x) && 
        {side _x == _side} && 
        // Allow the Commander to take over if the group is IDLE OR just doing a generic A-Life patrol
        {(_x getVariable ["VCC_Order", "IDLE"]) in ["IDLE", "ROUTINE"]} &&
        // BUT do not interrupt them if they are literally sleeping/off-duty
        {!(_x getVariable ["VCC_isDismissed", false])}
    };
    
    if (count _availableGroups == 0) exitWith {};

    // --- 1. DEFENSIVE ASSESSMENT (FOB PROTECTION) ---
    // Identify my FOBs that have enemies within 500m
    private _myFOBs = VCC_Objective_Locs select { 
        (true) &&
        {(_x getVariable ["VCC_FOBSide", sideUnknown]) == _side} 
    };

    private _threatenedFOBs = _myFOBs select {
        private _fobPos = getPos _x;
        { side _x != _side && {side _x != civilian} && {(leader _x distance _fobPos) < 500} } count VCC_TrackedGroups > 0
    };

    // If a FOB is in trouble, peel off the nearest available group to defend it
    {
        if (count _availableGroups == 0) exitWith {};
        private _fobPos = getPos _x;
        private _defender = [_availableGroups, _fobPos] call BIS_fnc_nearestPosition;
        
        // Assign Defense Order
        _defender setVariable ["VCC_Order", "DEFEND_FOB", true];
        [_defender] call VCC_fnc_clearWaypoints;
        private _wp = _defender addWaypoint [_fobPos, 0];
        _wp setWaypointType "SAD";
        _wp setWaypointBehaviour "AGGRESSIVE";
        
        // Remove this group from the available list so it doesn't get assigned a PUSH order below
        _availableGroups = _availableGroups - [_defender];
        [format ["STRATEGIC: %1 is redirecting %2 to defend a threatened FOB!", _side, groupId _defender]] remoteExec ["systemChat", 0];
    } forEach _threatenedFOBs;

    // --- 2. TARGET IDENTIFICATION ---
    private _enemyLocs = VCC_Objective_Locs select { 
        private _mkr = _x getVariable ["VCC_MarkerName", ""];
        private _mkrColor = getMarkerColor _mkr;
        (typeName _mkr == "STRING") && 
        {_mkr != ""} && 
        {typeName _mkrColor == "STRING"} && 
        {_mkrColor isNotEqualTo _sideColor} 
    };

    // --- 3. ASSIGN STANDARD ORDERS ---
    {
        private _grp = _x;
        private _leader = leader _grp;

        // --- BRANCH A: CONVENTIONAL ARMY LOGIC (BLUFOR/OPFOR) ---
        if (_side != VCC_INSURGENT_SIDE) then {
            if (count _enemyLocs > 0) then {
                // PUSH to next objective
                private _target = [_enemyLocs, _leader] call BIS_fnc_nearestPosition;
                _grp setVariable ["VCC_Order", "PUSH", true];
                [_grp] call VCC_fnc_clearWaypoints;
                private _wp = _grp addWaypoint [getPos _target, 0];
                _wp setWaypointType "SAD";
                _wp setWaypointBehaviour "AWARE";
            } else {
                // ALL CAPTURED: Secure and hold territory
                private _myLocs = VCC_Objective_Locs select { 
                    private _mColor = getMarkerColor (_x getVariable ["VCC_MarkerName", ""]);
                    (typeName _mColor == "STRING") && {_mColor == _sideColor} 
                };
                
                if (count _myLocs > 0) then {
                    private _home = [_myLocs, _leader] call BIS_fnc_nearestPosition;
                    
                    // Logic: 40% Garrison inside, 60% Patrol the perimeter
                    if (random 1 > 0.4) then {
                        [_grp, _home, 150] call VCC_fnc_patrolObjective;
                    } else {
                        [_grp, getPos _home] spawn VCC_fnc_garrisonGroup;
                    };
                };
            }
        };

        // --- BRANCH B: INSURGENT LOGIC (COIN MODE) ---
        if (_side == VCC_INSURGENT_SIDE) then {
            private _players = allPlayers select {alive _x};
            
            if (count _players > 0) then {
                // Priority 1: STALK Players
                private _targetPlayer = [_players, _leader] call BIS_fnc_nearestPosition;
                _grp setVariable ["VCC_Order", "STALK", true];
                [_grp] call VCC_fnc_clearWaypoints;
                
                private _stalkPos = [getPos _targetPlayer, 150, 300, 3, 0, 20, 0] call BIS_fnc_findSafePos;
                private _wp = _grp addWaypoint [_stalkPos, 0];
                _wp setWaypointType "SAD";
                _wp setWaypointBehaviour "STEALTH";
                _wp setWaypointSpeed "LIMITED";
            } else {
                // Priority 2: Harass the nearest conventional objective
                if (count _enemyLocs > 0) then {
                    private _targetObj = [_enemyLocs, _leader] call BIS_fnc_nearestPosition;
                    [_grp, _targetObj, 500] call VCC_fnc_patrolObjective;
                };
            };
        };
    } forEach _availableGroups;
};


// 1. Initialize Objectives FIRST
// --- FIXED OBJECTIVE INIT & MAIN LOOP ---
VCC_Objective_Locs = [];
{
    // Fix: Only push the location object if it was successfully created
    if ((markerType _x == "mil_objective") || (["obj", _x] call BIS_fnc_inString)) then {
        private _loc = createLocation ["NameVillage", markerPos _x, 100, 100];
        _loc setVariable ["VCC_MarkerName", _x];
        VCC_Objective_Locs pushBack _loc;
    };
} forEach allMapMarkers;

// --- VCC UNIFIED STRATEGIC & A-LIFE MAIN LOOP ---
[] spawn {
    sleep 2;
    private _lastObjCheck = 0;

    while {true} do {
        if (!isNil "VCC_TERMINATE_OLD_LOOP" && {VCC_TERMINATE_OLD_LOOP}) exitWith {
            diag_log "VCC: Unified Combat System Loop Terminated.";
        };
        
        private _players = allPlayers select {alive _x};
        if (count _players == 0) then { sleep 5; continue; };

        VCC_TrackedGroups = VCC_TrackedGroups select { !isNull _x && {count units _x > 0} };

        private _allActive = allGroups select { 
            alive leader _x && 
            {!isPlayer leader _x} && 
            {!(_x getVariable ["VCC_Ignore", false])} 
        };

        { [_x] call VCC_fnc_registerGroup; } forEach (_allActive - VCC_TrackedGroups);

        // --- 2. THE SIMULATION & INTEGRATION LOOP ---
        {
            private _grp = _x;
            private _leader = leader _grp;
            
            if (!isNull _leader && {alive _leader}) then {
                // FIX: Use IF instead of CONTINUE for forEach compatibility
                if !(_grp getVariable ["VCC_isGarrisoned", false]) then {
                    
                    private _distToPlayer = 9999;
                    {
                        private _d = _x distance _leader;
                        if (_d < _distToPlayer) then { _distToPlayer = _d; };
                    } forEach (allPlayers select {alive _x});

                    private _currentOrder = _grp getVariable ["VCC_Order", "IDLE"];
                    private _isDismissed = _grp getVariable ["VCC_isDismissed", false];

                    // SIMULATION STATE
                    private _targetState = "NONE";
                    if (_distToPlayer < VCC_CACHE_DISTANCE) then { _targetState = "LOD"; };
                    if (_distToPlayer < VCC_FORCED_SIM_DISTANCE || behaviour _leader == "COMBAT") then { _targetState = "FULL"; };

                    [_grp, _targetState] call VCC_fnc_setSimulation;

                    // VIRTUAL MOVEMENT
                    if (_targetState != "FULL") then {
                        [_grp] call VCC_fnc_virtualMove;
                        if (!_isDismissed) then { [_grp] call VCC_fnc_handleVirtualCombat; };
                    };

                    // A-LIFE TRIGGER (Only if truly IDLE and not in combat)
                    if (!_isDismissed && {_currentOrder == "IDLE"} && {behaviour _leader != "COMBAT"}) then {
                        if (time - (_grp getVariable ["VCC_LastOrderTime", 0]) > 60) then {
                            [_grp] spawn VCC_fnc_getDailyRoutine;
                        };
                    };
                } else {
                    // If Garrisoned, ensure they stay simulated so they can shoot out of windows
                    [_grp, "FULL"] call VCC_fnc_setSimulation;
                };
            };
        } forEach VCC_TrackedGroups;

        // --- 5. STRATEGIC COMMANDER LOGIC ---
        if (time > _lastObjCheck) then {
            _lastObjCheck = time + 20;
            [] call VCC_fnc_updateSectors;
            
            // Run High Command only for groups NOT garrisoned
            private _activeGroups = VCC_TrackedGroups select { !(_x getVariable ["VCC_isGarrisoned", false]) };
            
            { 
                [ _x, _activeGroups ] call VCC_fnc_commanderUpdate; 
            } forEach [west, east, resistance];

            { 
                if ((_x getVariable ["VCC_Order", "IDLE"]) != "IDLE") then {
                    _x setVariable ["VCC_LastOrderTime", time]; 
                };
            } forEach VCC_TrackedGroups;
        }; 

        sleep VCC_CHECK_INTERVAL;
    };
};