/*
    VCC_StaticDefenses.sqf - Manned Assets Fix
*/
if (!isServer) exitWith {};

waitUntil {!isNil "VCC_fnc_registerGroup" && !isNil "VCC_fnc_garrisonGroup" && time > 15}; 

private _infTypes = ["I_G_Soldier_SL_F","I_G_Soldier_M_F","I_G_Soldier_F","I_G_Soldier_lite_F","I_G_Soldier_LAT2_F"]; 
private _staticMGs = ["I_G_HMG_02_high_F"]; 
private _carTypes = ["I_G_Offroad_01_armed_F"];

{
    if (markerType _x == "mil_objective" && {getMarkerColor _x == "ColorGreen"}) then {
        private _pos = markerPos _x;
        
        try {
            // --- 1. THE GARRISON GROUP (Infantry Only) ---
            private _infGrp = createGroup [resistance, true];
            for "_i" from 1 to 4 do {
                private _type = selectRandom _infTypes;
                private _u = _infGrp createUnit [_type, _pos, [], 10, "CAN_COLLIDE"];
                _u setVariable ["VCC_spawnedByStatic", true, true];
                [_u, _type] spawn { params ["_u", "_t"]; sleep 0.5; _u setUnitLoadout (getUnitLoadout _t); };
            };
            // Send only infantry to buildings
            [_infGrp, _pos] spawn VCC_fnc_garrisonGroup;
            [_infGrp] call VCC_fnc_registerGroup;

            // --- 2. THE VEHICLE + DRIVER (Separate Group) ---
            private _vPos = [_pos, 10, 35, 3, 0, 0.3, 0] call BIS_fnc_findSafePos;
            if (count _vPos == 2) then {
                private _veh = createVehicle [selectRandom _carTypes, _vPos, [], 0, "NONE"];
                private _vehGrp = createGroup [resistance, true]; // New group for vehicle
                private _drv = _vehGrp createUnit [selectRandom _infTypes, _vPos, [], 0, "CAN_COLLIDE"];
                
                _drv moveInDriver _veh;
                _drv assignAsDriver _veh;
                
                _drv setVariable ["VCC_spawnedByStatic", true, true];
                [_drv, (typeOf _drv)] spawn { params ["_u", "_t"]; sleep 0.5; _u setUnitLoadout (getUnitLoadout _t); };
                
                [_vehGrp] call VCC_fnc_registerGroup;
            };

            // --- 3. THE STATIC MG + GUNNER (Separate Group) ---
            private _mPos = [_pos, 5, 20, 2, 0, 0.5, 0] call BIS_fnc_findSafePos;
            if (count _mPos == 2) then {
                private _mg = createVehicle [selectRandom _staticMGs, _mPos, [], 0, "NONE"];
                private _gunnerGrp = createGroup [resistance, true]; // New group for MG
                private _gnr = _gunnerGrp createUnit [selectRandom _infTypes, _mPos, [], 0, "CAN_COLLIDE"];
                
                _gnr moveInGunner _mg;
                _gnr assignAsGunner _mg;
                
                // Static gunners should stay in the gun!
                _gnr disableAI "PATH"; 
                
                _gnr setVariable ["VCC_spawnedByStatic", true, true];
                [_gnr, (typeOf _gnr)] spawn { params ["_u", "_t"]; sleep 0.5; _u setUnitLoadout (getUnitLoadout _t); };
                
                [_gunnerGrp] call VCC_fnc_registerGroup;
            };

        } catch {
            diag_log format ["VCC STATIC ERROR: %1", _exception];
        };
        sleep 0.2;
    };
} forEach allMapMarkers;