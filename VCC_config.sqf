/*
    VCC Framework - Virtual Combat & Caching
    Created by: Meps
    License: CC BY 4.0 (Attribution Required)
*/

// --- GLOBAL CONFIGURATION VARIABLES ---


// Combat Tunables
VCC_SUPPORT_CHANCE = 0.15;      
VCC_SUPPORT_COOLDOWN = 60;     
VCC_SUPPORT_TYPES = ["ARTY", "CAS"]; 
VCC_OBJ_RADIUS = 150; // Or whatever radius you prefer

// Assets - Mission creator puts classnames here
VCC_ARTY_ASSETS_WEST = ["B_MBT_01_arty_F"]; 
VCC_CAS_ASSETS_WEST  = ["B_Plane_CAS_01_dynamicLoadout_F"];
VCC_ARTY_ASSETS_EAST = ["O_MBT_02_arty_F"];
VCC_CAS_ASSETS_EAST  = ["O_Plane_CAS_02_dynamicLoadout_F"];

// Tunables - Virtual Combat & Caching System
VCC_CACHE_DISTANCE = 2000;    
VCC_CHECK_INTERVAL = 10;     

// Sleeper / Ambush Tunables
VCC_CIV_JOIN_CHANCE = 0.45;             
VCC_SLEPER_ACTIVATION_RADIUS = 250;     
VCC_SLEEPR_ACTIVATION_LINE_OF_SIGHT = true; 
VCC_AMBUSH_STEALTH_RADIUS = 500;        
VCC_AMBUSH_TRIGGER_RADIUS = 50;         
VCC_AMBUSH_RETREAT_DISTANCE = 300;      

// Urban / Grozny mechanics
VCC_ELEVATION_ADVANTAGE = 20;           
VCC_URBAN_HOME_TURF_MULTIPLIER = 2;     
VCC_ONE_BY_ONE_CITY = true;             

// Insurgent / Sleeper tunables
VCC_INSURGENT_CLASSES = ["I_G_Soldier_SL_F","I_G_Soldier_M_F","I_G_Soldier_F","I_G_Soldier_lite_F","I_G_Soldier_LAT2_F"]; 
VCC_INSURGENT_SIDE = resistance; 

// Reinforcement Transport Assets - Mission creator customizes these
VCC_REINFORCE_TRANSPORT_WEST  = ["B_Truck_01_transport_F", "B_APC_Wheeled_01_cannon_F", "B_MRAP_01_F"];
VCC_REINFORCE_TRANSPORT_EAST  = ["O_Truck_03_transport_F", "O_APC_Wheeled_02_rcws_v2_F", "O_MRAP_02_F"];

// Hideout Mechanics
VCC_HIDEOUT_OBJECT = "Box_FIA_Ammo_F"; 
VCC_HIDEOUT_FLAG = "Flag_FIA_F";    
VCC_HIDEOUT_DYNAMIC_COUNT = 9;         // Total hideouts desired on map
VCC_HIDEOUT_LOC_PREFERENCE = "URBAN";  // "URBAN", "WILDERNESS", or "RANDOM"

// Civilian spawn tunables
VCC_CIV_SPAWN_ENABLED = true;       
VCC_CIV_SPAWN_INTERVAL = 5;        
VCC_CIV_MAX_ACTIVE = 60;            
VCC_CIV_SPAWN_GROUP_MIN = 2;        
VCC_CIV_SPAWN_GROUP_MAX = 4;        
VCC_CIV_SPAWN_RADIUS_FROM_TOWN = 60; 
VCC_CIV_CLASSES = [
    "C_man_1",             // Basic civilian
    "C_man_1_1_F",         // Afro hair
    "C_man_1_2_F",         // Asian features
    "C_man_1_3_F",         // European
    "C_man_polo_1_F",      // Casual polo
    "C_man_polo_2_F",      // Another polo variant
    "C_man_polo_4_F",      // Polo + different pants
    "C_man_polo_5_F",      // Short sleeves polo
    "C_man_shorts_2_F",    // Shorts + t-shirt
    "C_man_shorts_4_F",    // Shorts variant
    "C_Man_casual_1_F",    // Casual 1 (Contact DLC, but often used)
    "C_Man_casual_4_F",    // Casual 4
    "C_Man_casual_6_F"     // Casual 6 (good variety)
];
VCC_CIV_SPAWN_MIN_PLAYER_DISTANCE = 200; 
VCC_HEARTS_AND_MINDS = 0.9; 

// Morale Dialogues
VCC_CHAT_HIGH_MORALE = ["Let's get 'em!", "Contact! Light 'em up!", "Pushing forward, keep the pressure on!", "Easy pickings today, boys.", "Area is almost clear. Good work everyone."];
VCC_CHAT_MED_MORALE = ["Stay sharp. Don't want any more surprises.", "Keep your intervals. I want everyone going home today.", "Radio's quiet... I don't like it.", "Watch those windows. The locals are getting restless.", "Another day, another village. Let's just get it done."];
VCC_CHAT_LOW_MORALE = ["I wish I could write home right now...", "I told my sister not to tell Mom what I'm doing...", "Is this ever going to end?", "I'm tired, man. Just tired.", "Do you think they even remember us back home?", "Every house looks the same...", "I'm done with this place. Just want a real bed."];

publicVariable "VCC_CACHE_DISTANCE";
publicVariable "VCC_CHECK_INTERVAL";
publicVariable "VCC_CIV_JOIN_CHANCE";
publicVariable "VCC_SLEPER_ACTIVATION_RADIUS";
publicVariable "VCC_CIV_MAX_ACTIVE";
publicVariable "VCC_HEARTS_AND_MINDS";
publicVariable "VCC_REINFORCE_TRANSPORT_WEST";
publicVariable "VCC_REINFORCE_TRANSPORT_EAST";