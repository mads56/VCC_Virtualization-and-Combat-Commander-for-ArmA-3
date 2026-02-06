/*
VCC FOB SYSTEM - OPFOR EDITION (Commander Resource Edition)
INTEGRATED VERSION: Logistics + Dynamic Roadblocks

CUSTOMIZATION NOTE: 
All variables in the "USER CONFIGURATION" section below are designed to be edited.
The functions beneath rely on these variables for all logic, classes, and balances.


*/

// --- 0. USER CONFIGURATION ---

// Assets & Units
VCC_APC_CLASS       = "O_APC_Wheeled_02_rcws_v2_F";
VCC_TANK_CLASS      = "O_MBT_02_cannon_F";
VCC_CREW_CLASS      = "O_crew_F";
VCC_PILOT_CLASS     = "O_helipilot_F";
VCC_HELI_CLASS      = "O_Heli_Light_02_unarmed_F";
VCC_SUPPLY_CRATE    = "O_CargoNet_01_ammo_F";
VCC_INF_GROUP_TYPE  = (configfile >> "CfgGroups" >> "East" >> "OPF_F" >> "Infantry" >> "OIA_InfTeam");

// Recruitment List [Classname, Display Name, Color Hex]
VCC_RECRUIT_LIST = [
["O_Soldier_F", "Rifleman", "#FFFFFF"],
["O_Soldier_AR_F", "Autorifleman", "#FFFFFF"],
["O_Soldier_GL_F", "Grenadier", "#FFFFFF"],
["O_medic_F", "Medic", "#FFCCCC"],
["O_Soldier_LAT_F", "AT Specialist", "#CCFFCC"],
["O_sharpshooter_F", "Marksman", "#CCCCFF"],
["O_soldier_UAV_F", "UAV Operator", "#FFFFCC"],
["O_Soldier_AA_F", "AA Specialist", "#CCFFFF"]
];

// Logistics & Balance
VCC_STARTING_SUPPLIES   = 10;   // Default crates per truck
VCC_STRATEGIC_REWARD    = 50;   // Resources granted by Strategic Resupply
VCC_DROP_COOLDOWN_TIME  = 420;  // Seconds between strategic drops
VCC_MAX_SQUAD_SIZE      = 12;   // Maximum units in player squad for recruitment
VCC_OFFSET_BUILD_DIST   = 15;   // How far from a truck a building spawns

// Roadblock Settings
VCC_RB_COUNT            = 15;   // How many roadblocks to spawn
VCC_RB_SEARCH_RADIUS    = 400;  // Radius to look for a road near random point
VCC_RB_MARKER_TYPE      = "Empty"; // Type of marker created at roadblock (e.g. "o_inf")
VCC_RB_UNIT_CLASSES     = ["O_Soldier_TL_F", "O_Soldier_AR_F", "O_Soldier_GL_F", "O_Soldier_LAT_F"];

// Resource Costs [Type, Cost]
// The correct syntax for Arma 3
VCC_FOB_COSTS = createHashMapFromArray [
    ["HQ", 0], 
    ["LOGISTICS", 0], 
    ["MEDICAL", 0], 
    ["DEFENSE", 0],
    ["BARRACKS", 1], 
    ["VEHICLE_DEPOT", 1], 
    ["FLIGHT_DECK", 1],
    ["ELITE_APC", 2], 
    ["ELITE_TANK", 3]
];

VCC_Objective_Locs = []; // Initialize the array so HQ building works

// Roadblock Composition
VCC_roadblock_objects = [
["Land_BagBunker_Tower_F", [-7.82, 5.99, 0], 226],
["Land_CncBarrier_F", [7.16, -0.51, 0], 45],
["Land_CncBarrier_F", [5.29, 1.33, 0], 44],
["Land_CncBarrier_F", [8.12, -2.81, 0], 89],
["Land_CncBarrier_F", [7.16, -5.06, 0], 137],
["Land_CncBarrier_F", [-2.21, 9.23, 0], 45],
["Land_CncBarrier_F", [-4.09, 11.09, 0], 44],
["Land_CncBarrier_F", [-6.34, 12.05, 0], 2],
["Land_CncBarrier_F", [-8.64, 11.11, 0], 314],
["RoadBarrier_F", [-1.10, 10.73, 0], 48],
["RoadBarrier_F", [6.90, 2.61, 0], 41]
];

// --- 1. CORE FUNCTIONS ---

VCC_fnc_initSupplyTruck = {
    params ["_truck", ["_supplies", VCC_STARTING_SUPPLIES]];
    if (isNull _truck || !alive _truck) exitWith {};

    if (isServer) then {
        if (isNil {_truck getVariable "VCC_crates_left"}) then {
            _truck setVariable ["VCC_crates_left", _supplies, true];
        };
    };

    // Safely check if the ID is a number before trying to remove it
    private _existingID = _truck getVariable ["VCC_unloadActionID", -1];
    if (_existingID isEqualType 0 && {_existingID != -1}) then {
        _truck removeAction _existingID;
    };

    private _actionID = _truck addAction [
        "<t color='#FF3300' size='1.2'>Unload Construction Crate</t>", 
        {
            params ["_target", "_caller"];
            [_target] remoteExec ["VCC_fnc_spawnCrate", 2];
        }, 
        [], 10, true, true, "", 
        "(_target getVariable ['VCC_crates_left', 0] > 0) && (speed _target < 1)"
    ];
    
    // Store the actual NUMBER ID
    _truck setVariable ["VCC_unloadActionID", _actionID];
};

VCC_fnc_spawnCrate = {
params ["_truck"];
if (!isServer) exitWith {};
private _count = _truck getVariable ["VCC_crates_left", 0];
if (_count <= 0) exitWith {};
_truck setVariable ["VCC_crates_left", _count - 1, true];

private _pos = _truck modelToWorld [0, -12, 0];
private _crate = createVehicle [VCC_SUPPLY_CRATE, [0,0,100], [], 0, "CAN_COLLIDE"];
_crate setDir (getDir _truck);
_crate setPosATL [_pos select 0, _pos select 1, 0.1];
_crate setVariable ["VCC_ParentTruck", _truck, true];
[_crate] remoteExec ["VCC_fnc_addCrateAction", 0, _crate];


};

VCC_fnc_addCrateAction = {
params ["_crate"];
if (isNull _crate || {_crate getVariable ["VCC_ignore", false]}) exitWith {};

private _types = [
    ["HQ", "Command Hub [1]", "#FF3300", 10],
    ["BARRACKS", "Infantry Barracks [2]", "#00FF00", 9],
    ["LOGISTICS", "Logistics [1]", "#FFCC00", 8],
    ["MEDICAL", "Medical Station [1]", "#FFFFFF", 7],
    ["DEFENSE", "360 Bunker [1]", "#555555", 6],
    ["VEHICLE_DEPOT", "Heavy Depot [2]", "#FF8800", 5],
    ["FLIGHT_DECK", "Flight Deck [2]", "#00AAFF", 4]
];

{
    _x params ["_type", "_label", "_color", "_priority"];
    _crate addAction [format ["<t color='%1'>Unpack: %2</t>", _color, _label], {
        params ["_target", "_caller", "_id", "_args"];
        [_target, _args select 0, getDir _caller, true] remoteExec ["VCC_fnc_deployFOB", 2];
    }, [_type], _priority, true, true, "", "true"];
} forEach _types;

_crate addAction ["<t color='#AA00FF'>Unpack: Armored Platoon (Manned) [3]</t>", {
    params ["_target", "_caller"];
    [_target, "ELITE_APC", getDir _caller, true] remoteExec ["VCC_fnc_deployFOB", 2];
}, [], 3.5, true, true, "", "true"];

_crate addAction ["<t color='#AA00FF'>Unpack: Armored Platoon (Unmanned) [3]</t>", {
    params ["_target", "_caller"];
    [_target, "ELITE_APC", getDir _caller, false] remoteExec ["VCC_fnc_deployFOB", 2];
}, [], 3.4, true, true, "", "true"];

_crate addAction ["<t color='#FF0000'>Unpack: Panzer Division (Manned) [4]</t>", {
    params ["_target", "_caller"];
    [_target, "ELITE_TANK", getDir _caller, true] remoteExec ["VCC_fnc_deployFOB", 2];
}, [], 2.5, true, true, "", "true"];

_crate addAction ["<t color='#FF0000'>Unpack: Panzer Division (Unmanned) [4]</t>", {
    params ["_target", "_caller"];
    [_target, "ELITE_TANK", getDir _caller, false] remoteExec ["VCC_fnc_deployFOB", 2];
}, [], 2.4, true, true, "", "true"];


};

VCC_fnc_deployFOB = {
    params ["_origin", "_type", ["_playerDir", 0], ["_isManned", true]];
    if (!isServer || isNull _origin) exitWith {};

    private _truck = objNull;
    private _pos = getPosATL _origin;
    private _dir = _playerDir;
    private _side = side _origin; 

    // --- 1. SETUP ORIGIN & SUPPLIES ---
    if (_origin isKindOf "Car" || _origin isKindOf "Truck") then {
        _truck = _origin;
        private _offsetPos = _truck getPos [VCC_OFFSET_BUILD_DIST, _dir + 90];
        _pos = [_offsetPos, 0, 10, 3, 0, 20, 0] call BIS_fnc_findSafePos;
    } else {
        _truck = _origin getVariable ["VCC_ParentTruck", objNull];
    };

    private _extraNeeded = VCC_FOB_COSTS getOrDefault [_type, 0];
    if (_extraNeeded > 0) then {
        private _available = _truck getVariable ["VCC_crates_left", 0];
        if (isNull _truck || _available < _extraNeeded) exitWith {
            if (remoteExecutedOwner != 0) then {
                ["Construction Failed: Not enough supplies!"] remoteExec ["hint", remoteExecutedOwner];
            };
        };
        _truck setVariable ["VCC_crates_left", _available - _extraNeeded, true];
    };

    // --- 2. OBJECT DEFINITIONS ---
    private _objects = switch (_type) do {
        case "HQ": {
            selectRandom [
                [["Land_BagBunker_Small_F", [0, 0, 0], 0], ["Flag_CSAT_F", [4, 4, 0], 0], ["Land_InfoStand_V2_F", [0, -3, 0], 180]],
                [["Land_Cargo_HQ_V3_F", [0, 0, 0], 0], ["Flag_CSAT_F", [7, 2, 0], 90], ["Land_InfoStand_V2_F", [4, -4, 0], 0]]
            ]
        };
        case "BARRACKS": {
            selectRandom [
                [["Land_Cargo_House_V3_F", [0, 0, 0], 0], ["Land_HBarrier_01_line_5_tower_F", [8, 0, 0], 90], ["Land_HBarrier_01_line_5_tower_F", [-8, 0, 0], -90]],
                [["Land_Slum_House01_F", [0, 0, 0], 0], ["Land_CamoNet_OPFOR_F", [0, 0, 0], 0], ["Land_Sleeping_bag_brown_F", [3, 2, 0], 45]]
            ]
        };
        case "LOGISTICS": {[["Land_RepairDepot_01_green_F", [0, 0, 0], 0], ["Land_HelipadCircle_F", [0, -15, 0], 0], [VCC_SUPPLY_CRATE, [4, -4, 0], 0]]};
        case "MEDICAL": {
            [
                ["Land_MedicalTent_01_CSAT_brown_F", [0, 0, 0], 0], 
                [selectRandom ["Land_Stretcher_01_F", "Land_IntravenousStand_01_F"], [3, 3, 0], random 360]
            ]
        };
        case "DEFENSE": {
            selectRandom [
                [["Land_Cargo_Patrol_V3_F", [0, 0, 0], 0], ["Land_HBarrier_01_line_5_tower_F", [7, 7, 0], 45]],
                [["Land_BagBunker_Large_F", [0, 0, 0], 0], ["Land_BagFence_Round_F", [0, -7, 0], 180]]
            ]
        };
        case "VEHICLE_DEPOT": {[["Land_Cargo_House_V3_F", [0, 0, 0], 0], ["Land_HelipadSquare_F", [0, -12, 0], 0]]};
        case "FLIGHT_DECK": {[["Land_Radar_01_small_F", [0, 0, 0], 0], ["Land_HelipadRescue_F", [0, -20, 0], 0]]};
        case "ELITE_APC": {[["Land_Cargo_HQ_V3_F", [0, 0, 0], 0]]};
        case "ELITE_TANK": {[["Land_Cargo_Tower_V3_F", [0, 0, 0], 0]]};
        default {[]};
    };

    // --- 3. CREATION & ANCHOR IDENTIFICATION ---
    private _mainStructure = objNull;

    {
        _x params ["_class", "_rel", "_off"];
        private _rotX = (_rel select 0) * cos _dir + (_rel select 1) * sin _dir;
        private _rotY = -(_rel select 0) * sin _dir + (_rel select 1) * cos _dir;
        private _o = createVehicle [_class, [(_pos select 0) + _rotX, (_pos select 1) + _rotY, 0], [], 0, "CAN_COLLIDE"];
        _o setDir (_dir + _off);
        _o setVectorUp (surfaceNormal (getPosATL _o));
        
        // Identify the center-most building as the 'Heart' of the FOB for destruction logic
        if (_rel select 0 == 0 && _rel select 1 == 0) then { _mainStructure = _o; };

        if (_class == "Land_InfoStand_V2_F") then { [_o] remoteExec ["VCC_fnc_initRecruitment", 0, _o]; };
        if (_class == VCC_SUPPLY_CRATE) then { ["AmmoboxInit", [_o, true]] remoteExec ["BIS_fnc_arsenal", 0, _o]; };
    } forEach _objects;

    // Decoration (Flavor)
    for "_i" from 1 to (2 + floor random 4) do {
        private _flavorClass = selectRandom ["Land_CratesShabby_F", "Land_MetalBarrel_F", "Land_Tyres_F", "Land_Pallets_F", "Land_PortableLight_single_F"];
        private _fPos = _pos getPos [7 + random 8, random 360];
        private _flavor = createVehicle [_flavorClass, _fPos, [], 0, "CAN_COLLIDE"];
        _flavor setDir (random 360);
    };

    // --- 4. STRATEGIC REGISTRATION (HQ ONLY) ---
    if (_type == "HQ") then {
        [_side, _pos, format ["FOB %1", mapGridPosition _pos]] call BIS_fnc_addRespawnPosition;

        private _fobLoc = createLocation ["NameLocal", _pos, 150, 150];
        _fobLoc setVariable ["VCC_IsFOB", true];
        _fobLoc setVariable ["VCC_FOBSide", _side];

        private _mkrID = format ["VCC_FOB_%1_%2", _side, tickTime];
        private _mkr = createMarker [_mkrID, _pos];
        private _mType = if (_side == west) then {"b_hq"} else {"o_hq"};
        private _mColor = if (_side == west) then {VCC_COLOR_WEST} else {VCC_COLOR_EAST};
        
        _mkr setMarkerType _mType;
        _mkr setMarkerText format ["FOB %1", groupId (group _origin)];
        _mkr setMarkerColor _mColor;

        _fobLoc setVariable ["VCC_MarkerName", _mkrID];
        VCC_Objective_Locs pushBack _fobLoc;

        // --- 5. DESTRUCTION LOGIC ---
        if (!isNull _mainStructure) then {
            _mainStructure setVariable ["VCC_MyFOB", _fobLoc];
            _mainStructure addEventHandler ["Killed", {
                params ["_unit"];
                private _loc = _unit getVariable ["VCC_MyFOB", locationNull];
                if (!isNull _loc) then {
                    deleteMarker (_loc getVariable ["VCC_MarkerName", ""]);
                    VCC_Objective_Locs = VCC_Objective_Locs - [_loc];
                    deleteLocation _loc;
                    ["STRATEGIC: A Forward Base has been destroyed!"] remoteExec ["systemChat", 0];
                };
            }];
        };
        
        [format ["STRATEGIC: %1 has established a Forward Base at Grid %2", _side, mapGridPosition _pos]] remoteExec ["systemChat", 0];
    };

    // --- 6. DEFENDER / VEHICLE SPAWNING ---
    if (_type == "ELITE_APC" || _type == "ELITE_TANK") then {
        private _vehClass = if (_type == "ELITE_APC") then { VCC_APC_CLASS } else { VCC_TANK_CLASS };
        private _spawnPos = [_pos, 15, 35, 7, 0, 0.3, 0] call BIS_fnc_findSafePos;
        if (count _spawnPos == 2) then {
            private _veh = createVehicle [_vehClass, _spawnPos, [], 0, "NONE"];
            _veh setDir _dir;
            if (_isManned) then {
                private _grp = createGroup _side;
                { _grp createUnit [VCC_CREW_CLASS, _spawnPos, [], 0, "NONE"] moveInAny _veh; } forEach [1,2,3];
                [_grp, _pos, 400] call BIS_fnc_taskPatrol;
                if (!isNil "VCC_fnc_registerGroup") then { [_grp] call VCC_fnc_registerGroup; };
            } else {
                clearWeaponCargoGlobal _veh; clearMagazineCargoGlobal _veh; clearItemCargoGlobal _veh;
            };
        };
    };

    if (_type == "BARRACKS") then {
        for "_i" from 1 to 2 do {
            // Force the side to EAST (OPFOR) regardless of the truck's side
            private _g = [_pos, east, VCC_INF_GROUP_TYPE] call BIS_fnc_spawnGroup;
            
            // Wait a frame to ensure units exist, then force them into the side
            {
                [_x] joinSilent createGroup east;
            } forEach (units _g);

            [_g, _pos, 150] call bis_fnc_taskPatrol;
            if (!isNil "VCC_fnc_registerGroup") then { [_g] call VCC_fnc_registerGroup; };
        };
    };

    // Cleanup blueprint
    if !(_origin isKindOf "Car" || _origin isKindOf "Truck") then {
        deleteVehicle _origin; 
    };
};

// --- RECRUITMENT FUNCTION ---
VCC_fnc_initRecruitment = {
    params ["_terminal"];
    if (isNull _terminal) exitWith {};
    removeAllActions _terminal;

    {
        _x params ["_class", "_name", "_color"];
        _terminal addAction [
            format ["<t color='%1'>Recruit %2</t>", _color, _name], 
            {
                params ["_target", "_caller", "_id", "_class"];
                private _maxSize = missionNamespace getVariable ["VCC_MAX_SQUAD_SIZE", 10];
                if (count (units group _caller) >= _maxSize) exitWith { 
                    hint parseText "<t color='#ff0000'>Squad Full!</t>"; 
                };
                private _unit = (group _caller) createUnit [_class, getPos _target, [], 5, "FORM"];
                [_unit] joinSilent (group _caller);
                [_unit] remoteExec ["VCC_fnc_registerGroup", 2]; 
                hint format ["Recruited %1", getText (configFile >> "CfgVehicles" >> _class >> "displayName")];
            }, 
            _class, 1.5, true, true, "", "true", 5
        ];
    } forEach (missionNamespace getVariable ["VCC_RECRUIT_LIST", []]);

    _terminal addAction [
        "<t color='#FF8800'>[COMMANDER] Request Strategic Resupply</t>", 
        {
            params ["_target", "_caller"];
            private _cooldown = missionNamespace getVariable ["VCC_DropCooldown", 0];
            private _wait = missionNamespace getVariable ["VCC_DROP_COOLDOWN_TIME", 600];
            if (_cooldown > time) exitWith { 
                hint format ["Strategic drop busy. Wait %1s.", ceil(_cooldown - time)];
            };
            [getPos _caller] remoteExec ["VCC_fnc_requestSupplyDrop", 2];
            missionNamespace setVariable ["VCC_DropCooldown", time + _wait, true];
            hint "Strategic supply drop inbound to your GPS coordinates.";
        }, 
        [], 1, true, true, "", "true", 5
    ];
};

// --- RECRUITMENT & SUPPLY DROP FUNCTION ---
VCC_fnc_requestSupplyDrop = {
    params ["_pos"];
    if (!isServer) exitWith {};

    // 1. Identify Side and Class
    private _side = east; // Standardized for your OPFOR mission
    private _heliClass = missionNamespace getVariable ["VCC_HELI_CLASS", "O_Heli_Light_02_unarmed_F"]; 

    private _spawnPos = [_pos, 1500, 2000, 0, 0, 0, 0] call BIS_fnc_findSafePos;
    
    // 2. Spawn Vehicle
    private _heliGroupArr = [[_spawnPos select 0, _spawnPos select 1, 150], 0, _heliClass, _side] call BIS_fnc_spawnVehicle;
    private _heli = _heliGroupArr select 0;
    private _grp = _heliGroupArr select 2;

    // 3. CRITICAL: Tell the VCC Strategic Loop to leave this pilot alone!
    _grp setVariable ["VCC_Ignore", true, true];
    _heli sideChat "Commander Dispatch: Strategic assets inbound to target coordinates.";

    // --- 4. Handle the flight and drop (NOW INSIDE THE FUNCTION) ---
    [_heli, _grp, _pos] spawn {
        params ["_heli", "_grp", "_dropPos"];
        
        // Clear any auto-generated waypoints from spawnVehicle
        while {count waypoints _grp > 0} do { deleteWaypoint [_grp, 0]; };

        // Move to position
        private _wp = _grp addWaypoint [_dropPos, 0];
        _wp setWaypointType "MOVE";
        _wp setWaypointBehaviour "CARELESS"; 
        _wp setWaypointSpeed "NORMAL";
        _wp setWaypointCompletionRadius 30;

        // Wait until they are actually close
        waitUntil { 
            sleep 2; 
            (isNull _heli) || !alive _heli || (_heli distance2D _dropPos < 150)
        };
        
        if (!alive _heli || isNull _heli) exitWith {};

        _heli sideChat "Standardizing altitude for drop...";
        sleep 3;

        // --- THE DROP LOGIC ---
        private _type = missionNamespace getVariable ["VCC_SUPPLY_CRATE", "O_CargoNet_01_ammo_F"];
        private _crate = createVehicle [_type, [0,0,0], [], 0, "CAN_COLLIDE"];
        _crate setVariable ["VCC_Ignore", true, true];
        
        private _hPos = getPosATL _heli;
        _crate setPosATL [_hPos select 0, _hPos select 1, (_hPos select 2) - 5];

        private _para = createVehicle ["O_Parachute_02_F", getPosATL _crate, [], 0, "CAN_COLLIDE"];
        _crate attachTo [_para, [0,0,0]];

        _heli sideChat "Package away. Returning to base.";

        // --- CRATE LANDING & REWARD ---
        // --- CRATE LANDING & REWARD ---
        [_crate] spawn {
            params ["_c"];
            
            // 1. Wait for the crate to be very close to the ground
            waitUntil { sleep 0.5; (isNull _c) || (getPosATL _c select 2) < 2 };
            if (isNull _c) exitWith {};

            // 2. Physical "Touchdown"
            detach _c; 
            _c setVelocity [0,0,-1]; // Give it a little nudge down to settle
            
            // 3. Visual marker so you can find it
            private _smoke = "SmokeShellOrange" createVehicle (getPos _c);
            
            // 4. Reward the Commander
            private _res = missionNamespace getVariable ["VCC_StrategicResources", 0];
            private _rew = missionNamespace getVariable ["VCC_STRATEGIC_REWARD", 50];
            missionNamespace setVariable ["VCC_StrategicResources", _res + _rew, true];
            
            ["STRATEGIC: Resupply Crate Landed. +50 Resources."] remoteExec ["systemChat", 0];

            // 5. Cleanup (Increased to 5 minutes so you can actually get there)
            // If you want it to STAY FOREVER, delete the lines below.
            sleep 300; 
            if (!isNull _c) then { deleteVehicle _c; };
        };

        // --- RTB AND CLEANUP ---
        private _rtbPos = [0,0,500];
        private _wpRTB = _grp addWaypoint [_rtbPos, 0];
        _wpRTB setWaypointType "MOVE";
        _wpRTB setWaypointSpeed "FULL";
        
        waitUntil { sleep 5; (isNull _heli) || !alive _heli || (_heli distance2D _rtbPos < 1000) };
        if (!isNull _heli) then {
            { deleteVehicle _x } forEach (units _grp + [_heli]);
        };
    };
};

// --- 2. ROADBLOCK DISTRIBUTION FUNCTIONS ---

VCC_fnc_spawnRoadblock = {
    params ["_spawnPos", "_direction"];
    if (!isServer) exitWith {};

    // Use the side designated as Conventional or Insurgent
    private _grp = createGroup VCC_VICTORY_SIDE; 

    // --- 1. SPAWN OBJECTS ---
    {
        _x params ["_class", "_relPos", "_relDir"];
        
        // FIX: rotateVector2D uses the angle, but needs the vector relative to [0,0,0]
        // We subtract the direction because Arma's setDir is clockwise, 
        // while standard math/rotateVector is counter-clockwise.
        private _rotPos = [_relPos, -_direction] call BIS_fnc_rotateVector2D;
        
        private _worldPos = _spawnPos vectorAdd _rotPos;
        private _obj = createVehicle [_class, _worldPos, [], 0, "CAN_COLLIDE"];
        
        // Apply final rotation
        _obj setDir (_direction + _relDir);
        
        // Ensure it sits flat on the road
        _obj setVectorUp surfaceNormal (getPosATL _obj);
        _obj enableDynamicSimulation true; 
    } forEach VCC_roadblock_objects;

    // --- 2. SPAWN UNITS ---
    {
        // Spawning units at _spawnPos (center) will clip them into H-Barriers.
        // We find a safe position within 10m of the center instead.
        private _safePos = [_spawnPos, 2, 12, 1, 0, 20, 0] call BIS_fnc_findSafePos;
        private _unit = _grp createUnit [_x, _safePos, [], 0, "NONE"];
        
        // Prevent the Strategic Loop from re-tasking these static guards
        _unit setVariable ["VCC_Ignore", true, true]; 
        
        // Basic AI setup
        _unit setUnitPos "UP";
        _unit enableDynamicSimulation true;
    } forEach VCC_RB_UNIT_CLASSES;

    // --- 3. LOGIC ---
    private _wp = _grp addWaypoint [_spawnPos, 0];
    _wp setWaypointType "HOLD"; 
    _grp setBehaviour "SAFE";
    
    // Enable group-level dynamic sim
    _grp enableDynamicSimulation true;
};


VCC_fnc_distributeRoadblocks = {
    if (!isServer) exitWith {};

    private _rbCount = missionNamespace getVariable ["VCC_RB_COUNT", 10];
    private _searchRadius = missionNamespace getVariable ["VCC_RB_SEARCH_RADIUS", 500];
    private _markerType = missionNamespace getVariable ["VCC_RB_MARKER_TYPE", "mil_dot"];

    if (getMarkerColor "BattleSpace" == "") exitWith {
        diag_log "VCC Error: Marker 'BattleSpace' not found on map!";
    };

    private _blacklist = allMapMarkers select { (_x find "VCC_roadblock_blacklist_") == 0 };

    for "_i" from 1 to _rbCount do { 
        // 1. Declare the variable as a default first to prevent "Undefined" errors
        private _targetPos = [0,0,0];
        
        // 2. Wrap the function call to catch nil returns
        private _foundPos = ["BattleSpace", 0, _blacklist, [0,0,0]] call BIS_fnc_randomPos;
        if (!isNil "_foundPos") then { _targetPos = _foundPos; };

        // 3. Now verify we have a valid array that isn't the error coordinate
        if (_targetPos isEqualType [] && { !(_targetPos isEqualTo [0,0,0]) }) then {
            private _nearRoads = _targetPos nearRoads _searchRadius;
            
            if (count _nearRoads > 0) then {
                private _road = selectRandom _nearRoads;
                private _pos = getPos _road;
                
                private _info = getRoadInfo _road;
                private _roadEndpoints = _info select 6; 
                
                // Safety check: ensure road info returned valid nodes
                if (count _roadEndpoints >= 2) then {
                    private _p1 = _roadEndpoints select 0;
                    private _p2 = _roadEndpoints select 1;
                    private _angle = [_p1, _p2] call BIS_fnc_dirTo;
                    
                    [_pos, _angle] spawn VCC_fnc_spawnRoadblock;
                    
                    private _mkrName = format ["VCC_roadblock_auto_%1", _i];
                    if (getMarkerColor _mkrName != "") then { deleteMarker _mkrName; };
                    
                    private _mkr = createMarker [_mkrName, _pos];
                    _mkr setMarkerType _markerType;
                    _mkr setMarkerText "CheckPoint";
                    _mkr setMarkerColor "ColorGUER"; 
                };
            } else {
                diag_log format ["[VCC] Roadblock %1: No road found within %2m of %3", _i, _searchRadius, _targetPos];
            };
        } else {
            diag_log format ["[VCC] Roadblock %1: randomPos failed (Blacklist overlap or BattleSpace too small?)", _i];
        };
    };
};


// --- 3. NETWORKING & INIT ---

// --- 1. Global Broadcast ---
// Note: publicVariable only sends the VALUE. 
// If these are functions defined in your script, they are already in missionNamespace.
{ publicVariable _x } forEach [
    "VCC_fnc_initSupplyTruck", "VCC_fnc_spawnCrate", "VCC_fnc_addCrateAction",
    "VCC_fnc_deployFOB", "VCC_fnc_initRecruitment", "VCC_fnc_requestSupplyDrop",
    "VCC_SUPPLY_CRATE", "VCC_STRATEGIC_REWARD"
];

if (isServer) then {
    // --- 2. Roadblock Initialization ---
    [] spawn {
        waitUntil {time > 10};
        if (!isNil "VCC_fnc_distributeRoadblocks") then {
            [] call VCC_fnc_distributeRoadblocks;
        };
    };

    // --- 3. Optimized Vehicle Monitor ---
    // --- Optimized Vehicle Monitor ---
    // --- 3. Optimized Vehicle Monitor (Filtered by Class) ---
    [] spawn {
        // Ensure functions are defined before starting
        waitUntil {time > 5}; 
        
        while {true} do {
            {
                private _veh = _x;
                // Only process living vehicles that haven't been initialized
                if (alive _veh && {(_veh getVariable ["VCC_ActionInitialized", false]) isEqualTo false}) then {
                    
                    private _crateCount = 0;

                    // Improved Type Checking Logic
                    if (_veh isKindOf "Truck_F") then {
                        _crateCount = 4; 
                    } else {
                        if (_veh isKindOf "Wheeled_APC_F" || _veh isKindOf "Tank") then {
                            _crateCount = 1;
                        } else {
                            if (_veh isKindOf "Car") then {
                                _crateCount = 2;
                            };
                        };
                    };

                    // Only apply if it's a valid logistics vehicle
                    if (_crateCount > 0) then {
                        _veh setVariable ["VCC_ActionInitialized", true, true];
                        
                        // We use the object as the remoteExec target to ensure 
                        // that the action persists for JIP players.
                        [_veh, _crateCount] remoteExec ["VCC_fnc_initSupplyTruck", 0, _veh]; 
                        
                        diag_log format ["[VCC] Initialized %1 with %2 crates", typeOf _veh, _crateCount];
                    };
                };
            } forEach vehicles;
            sleep 10;
        };
    };
};

VCC_FOB_System_Loaded = true;
publicVariable "VCC_FOB_System_Loaded";
systemChat "VCC: COMMANDER LOGISTICS & ROADBLOCKS READY";