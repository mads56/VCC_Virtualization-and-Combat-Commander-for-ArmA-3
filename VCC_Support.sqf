/*
    VCC Support Manager (Multiplayer Optimized)
    Handles spawning of CAS, Arty, and Transport.
*/

// =======================================================================================
// ARTY SUPPORT
// =======================================================================================

VCC_fnc_callArty = {
    params ["_pos", "_side", "_requester"];
    
    // Only the server should handle the actual spawning/creation
    if (!isServer) exitWith { 
        // If a client called this, send it to the server
        _this remoteExec ["VCC_fnc_callArty", 2];
    };

    private _type = if (_side == west) then {"Smoke_155mm_AMOS"} else {"Smoke_120mm_AMOS_White"};
    
    for "_i" from 1 to 6 do {
    if (!isNil "VCC_TERMINATE_OLD_LOOP" && {VCC_TERMINATE_OLD_LOOP}) exitWith {}; // Stop firing on restart
    private _dropPos = [_pos, 0, 50, 3, 0, 20, 0] call BIS_fnc_findSafePos;
        private _shell = _type createVehicle [(_dropPos select 0), (_dropPos select 1), 150];
        _shell setVelocity [0,0,-50];
        sleep (1 + random 2);
    };
};

// =======================================================================================
// CAS SUPPORT
// =======================================================================================

VCC_fnc_callCAS = {
    params ["_pos", "_side", "_type"]; 

    if (!isServer) exitWith { 
        _this remoteExec ["VCC_fnc_callCAS", 2];
    };

    private _westCAS = ["B_Plane_CAS_01_dynamicLoadout_F", "B_Heli_Attack_01_dynamicLoadout_F"];
    private _eastCAS = ["O_Plane_CAS_02_dynamicLoadout_F", "O_Heli_Attack_02_dynamicLoadout_F"];
    private _indpCAS = ["I_Plane_Fighter_03_dynamicLoadout_F", "I_Heli_light_03_dynamicLoadout_F"];

    private _selectedPool = switch (_side) do {
        case west: { _westCAS };
        case east: { _eastCAS };
        case resistance: { _indpCAS };
        default { _westCAS };
    };

    private _class = if (_type == "PLANE") then { _selectedPool select 0 } else { _selectedPool select 1 };
    
    private _spawnPos = _pos getPos [2500, random 360];
    private _vehArr = [[_spawnPos select 0, _spawnPos select 1, 400], 0, _class, _side] call BIS_fnc_spawnVehicle;
    private _veh = _vehArr select 0;
    private _grp = _vehArr select 2;
    _grp setVariable ["VCC_Ignore", true, true]; 

    _veh flyInHeight (if (_type == "PLANE") then {200} else {50});
    _veh setFuel 0.18;

    private _targets = allUnits select {
        alive _x && {side _x != _side} && {side _x != civilian} && {_x distance _pos < 600}
    };

    {
        private _wp = _grp addWaypoint [getPosATL _x, 0];
        _wp setWaypointType "DESTROY";
    } forEach _targets;

    private _sadWP = _grp addWaypoint [_pos, 100];
    _sadWP setWaypointType "SAD";

    [_veh, _grp, _spawnPos] spawn {
        params ["_v", "_g", "_home"];
        sleep 10; 
        private _outOfService = false;
        while {alive _v && !_outOfService} do {
            // --- ADD THE KILL SIGNAL CHECK ---
            if (!isNil "VCC_TERMINATE_OLD_LOOP" && {VCC_TERMINATE_OLD_LOOP}) exitWith {
                deleteVehicle _v; {deleteVehicle _x} forEach units _g;
            };

        sleep 10;

            private _hasAmmo = false;
            {
                if (getText (configFile >> "CfgMagazines" >> _x >> "category") in ["Missile", "Rocket", "Bomb"]) exitWith { _hasAmmo = true; };
            } forEach (magazines _v);

            if (fuel _v < 0.05 || !_hasAmmo) then {
                _outOfService = true;
                for "_i" from count (waypoints _g) - 1 to 0 step -1 do { deleteWaypoint [_g, _i]; };
                private _rtb = _g addWaypoint [_home, 0];
                _rtb setWaypointType "MOVE";
                _rtb setWaypointSpeed "FULL";
                _v sideChat "Bingo fuel/ammo. Returning to base.";
                waitUntil { sleep 5; (_v distance _home < 500) || !alive _v };
                { deleteVehicle _x } forEach (units _g);
                deleteVehicle _v;
                deleteGroup _g;
            };
        };
    };
};

// =======================================================================================
// TRANSPORT SUPPORT (The Map Selection Fix)
// =======================================================================================

VCC_fnc_callTransport = {
    params ["_requesterGrp"]; 
    
    // 1. Only run the Map UI for the person who actually requested it
    if (hasInterface && {local (leader _requesterGrp)}) then {
        
        if (playerSide == resistance) exitWith { systemChat "Access Denied: Independent forces do not have support clearance."; };

        systemChat "STRATCOM: Select Landing Zone (LZ) on your map.";
        openMap [true, false];

        // Pass the group as an argument to the click handler
        [ _requesterGrp ] onMapSingleClick {
            params ["_pos", "_units", "_shift", "_alt", "_reqGrp"];
            
            // Trigger the server-side spawn and close the map
            [_pos, _reqGrp] remoteExec ["VCC_fnc_spawnTransportServer", 2];
            
            onMapSingleClick "";
            openMap [false, false];
            true;
        };
    };
};

// This function runs ONLY on the Server to handle the actual logic
VCC_fnc_spawnTransportServer = {
    params ["_dest", "_reqGrp"];
    if (!isServer) exitWith {};

    private _side = side _reqGrp;
    private _leader = leader _reqGrp;

    // Visual feedback: Marker (Global)
    private _lzMkr = createMarker [format ["VCC_LZ_%1", time], _dest];
    _lzMkr setMarkerType "mil_pickup";
    _lzMkr setMarkerColor "ColorBlue";
    _lzMkr setMarkerText "REQUESTED LZ";

    private _westPool = ["B_Heli_Transport_01_F", "B_Heli_Attack_01_dynamicLoadout_F"];
    private _eastPool = ["O_Heli_Light_02_unarmed_F", "O_Heli_Attack_02_dynamicLoadout_F"];
    private _indpPool = ["I_Heli_Transport_02_F", "I_Heli_light_03_dynamicLoadout_F"];

    private _heliClasses = switch (_side) do {
        case west: { _westPool };
        case east: { _eastPool };
        case resistance: { _indpPool };
        default { _westPool };
    };

    private _startPos = _leader getPos [2000, random 360];
    _startPos set [2, 150];

    private _vArr = [_startPos, 0, (_heliClasses select 0), _side] call BIS_fnc_spawnVehicle;
    private _v = _vArr select 0;
    private _g = _vArr select 2;
    _g setVariable ["VCC_Ignore", true, true]; 
    
    private _eArr = [(_startPos getPos [50, 45]), 0, (_heliClasses select 1), _side] call BIS_fnc_spawnVehicle;
    private _ev = _eArr select 0;
    private _eg = _eArr select 2;
    _eg setVariable ["VCC_Ignore", true, true];
    
    _ev setFuel 0.5;
    _ev sideChat "Escort 'Reaper' is on station. Moving to your current position.";

    // Mission Logic Spawn
    [_v, _g, _ev, _eg, _reqGrp, _dest, _lzMkr, _startPos] spawn {
        params ["_v", "_g", "_ev", "_eg", "_reqGrp", "_dest", "_lzMkr", "_startPos"];
        
        private _leader = leader _reqGrp;

        private _fnc_safeLand = {
            params ["_heli", "_mode", "_escortGrp"];
            private _abort = false;
            private _initialDamage = damage _heli;
            _heli land _mode;
            while { (getPos _heli select 2) > 2 && alive _heli && !_abort } do {
                if ((damage _heli) > (_initialDamage + 0.05)) exitWith { _abort = true; };
                sleep 0.5;
            };
            if (_abort && alive _heli) then {
                _heli sideChat "LZ TOO HOT! Pulling up!";
                _heli flyInHeight 100;
                private _wpSAD = _escortGrp addWaypoint [getPos _heli, 0];
                _wpSAD setWaypointType "SAD";
                sleep 20;
                [_heli, _mode, _escortGrp] call _fnc_safeLand;
            };
        };

        // PICKUP
        _v sideChat "Inbound to your position. Pop smoke to confirm LZ.";
        _eg addWaypoint [getPos _leader, 0] setWaypointType "SAD";
        _g addWaypoint [getPos _leader, 0] setWaypointType "MOVE";
        
        waitUntil { 
            sleep 2; 
            (_v distance _leader < 300) || 
            !alive _v || 
            (!isNil "VCC_TERMINATE_OLD_LOOP" && {VCC_TERMINATE_OLD_LOOP}) 
        };

// Immediately check if we should exit
if (!isNil "VCC_TERMINATE_OLD_LOOP" && {VCC_TERMINATE_OLD_LOOP}) exitWith {
    deleteVehicle _v; deleteVehicle _ev;
    {deleteVehicle _x} forEach (units _g + units _eg);
};
        
        private _smokeFound = false;
        private _timeout = time + 300; 
        while {!_smokeFound && time < _timeout && alive _v} do {
            if (count (nearestObjects [_v, ["SmokeShell"], 150]) > 0) then { _smokeFound = true; };
            sleep 4;
        };

        if (!_smokeFound) exitWith { 
            _v sideChat "No smoke visual. Aborting mission. RTB."; 
            {_x setFuel 0.1} forEach [_v, _ev];
            deleteMarker _lzMkr;
        };

        [_v, "GET IN", _eg] call _fnc_safeLand;
        waitUntil { sleep 2; (getPos _v select 2 < 2) || !alive _v };
        waitUntil { sleep 2; ({_x in _v} count (units _reqGrp select {alive _x})) == ({alive _x} count (units _reqGrp)) || !alive _v };

        // TRANSIT
        _v sideChat "Solid copy. Heading to requested LZ now.";
        for "_i" from count (waypoints _eg) - 1 to 0 step -1 do { deleteWaypoint [_eg, _i]; };
        _eg addWaypoint [_dest, 0] setWaypointType "SAD";
        _g addWaypoint [_dest, 0] setWaypointType "MOVE";
        waitUntil { sleep 2; (_v distance _dest < 300) || !alive _v };

        // DROP-OFF
        [_v, "GET OUT", _eg] call _fnc_safeLand;
        waitUntil { sleep 2; ({_x in _v} count (units _reqGrp)) == 0 || !alive _v };

        // RTB
        _v sideChat "Drop-off complete. RTB. Good luck out there.";
        deleteMarker _lzMkr;
        {
            private _heli = _x select 0; private _grp = _x select 1;
            for "_i" from count (waypoints _grp) - 1 to 0 step -1 do { deleteWaypoint [_grp, _i]; };
            _grp addWaypoint [_startPos, 0] setWaypointType "MOVE";
            _heli setFuel 0.1;
        } forEach [[_v, _g], [_ev, _eg]];

        waitUntil { sleep 5; (_v distance _startPos < 800) || !alive _v };
        { deleteVehicle _x } forEach (units _g + units _eg + [_v, _ev]);
    };
};