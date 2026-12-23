// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import {Test, console} from "forge-std/Test.sol";
import {ArtToken} from "../src/ArtToken_vulnerable.sol";
import {AttaquantPrincipal, Attaquant, AttaquantReentrance} from "../src/ArtToken_Attaquant.sol";

contract VulnerableTest is Test {
    ArtToken market;
    AttaquantPrincipal pirate;
    address karim = makeAddr("karim"); // hacker
    address sara = makeAddr("sara");   // artist
    address dan = makeAddr("dan");     // honest user

    function setUp() public {
        market = new ArtToken();
        vm.deal(address(market), 10 ether);
        pirate = new AttaquantPrincipal(market);
        vm.deal(karim, 2 ether);
        vm.deal(dan, 2 ether);
    }

    receive() external payable {}

    function _creerOeuvreSara() internal {
        vm.prank(sara);
        market.creerOeuvre("art1", 10);
    }

    function _proprietaire(uint id) internal view returns (address owner) {
        (, owner,,,,,) = market.oeuvres(id);
    }

    function test_F1_volDesFonds() public {
        vm.prank(karim);
        pirate.f1_viderFonds();

        assertEq(address(pirate).balance, 10 ether);
        assertEq(address(market).balance, 0);
    }

    function test_F2_vendreOeuvreDesAutres() public {
        _creerOeuvreSara();
        vm.prank(karim);
        pirate.f2_vendreOeuvreDesAutres{value: 1}(1);

        assertEq(_proprietaire(1), address(pirate));
    }

    function test_F3_acheteurPaye() public {
        _creerOeuvreSara();
        vm.prank(sara);
        market.mettreEnVente(1, 1 ether);

        vm.prank(karim);
        pirate.f3_acheterRembourse{value: 1 ether}(1);

        console.log("Sara     :", sara.balance);
        console.log("Attaquant:", address(pirate).balance);

        assertEq(address(pirate).balance, 0.85 ether);
        assertEq(sara.balance, 0.1 ether);
    }

    function test_F4_transfertSansDroit() public {
        _creerOeuvreSara();
        vm.prank(karim);
        pirate.f4_volerOeuvre(1);

        assertEq(_proprietaire(1), address(pirate));
    }

    function test_F5_fraisAbusifs() public {
        _creerOeuvreSara();
        vm.prank(sara);
        market.mettreEnVente(1, 1 ether);

        vm.prank(karim);
        pirate.f5_bloquerVentes();

        vm.expectRevert();
        vm.prank(dan);
        market.acheterOeuvre{value: 1 ether}(1);
    }

    function test_F6_volDeLaPlateforme() public {
        vm.prank(karim);
        pirate.f6_prendrePlateforme();

        _creerOeuvreSara();
        vm.prank(sara);
        market.mettreEnVente(1, 1 ether);
        vm.prank(dan);
        market.acheterOeuvre{value: 1 ether}(1);

        assertEq(address(pirate).balance, 0.05 ether);
    }

    function test_F7_redevanceAbusive() public {
        uint id = pirate.f7_redevanceAbusive();
        vm.prank(dan);
        market.placerOffre{value: 1 ether}(id);

        vm.warp(block.timestamp + 2 hours);
        vm.expectRevert();
        market.cloturerEnchere(id);
    }

    function test_F8_enchereBloquee() public {
        _creerOeuvreSara();
        vm.prank(sara);
        market.lancerEnchere(1, 0, 1);

        Attaquant attaque = new Attaquant(market);
        vm.prank(karim);
        attaque.bloquerEnchere{value: 1 ether}(1);

        vm.expectRevert();
        vm.prank(dan);
        market.placerOffre{value: 2 ether}(1);
    }

    function test_F9_clotureImpossible() public {
        Attaquant attaque = new Attaquant(market);
        attaque.piegerEnchere();

        vm.prank(dan);
        market.placerOffre{value: 1 ether}(1);

        vm.warp(block.timestamp + 2 hours);
        vm.expectRevert();
        market.cloturerEnchere(1);

        assertEq(address(market).balance, 11 ether);
    }

    function test_F10_venteePendantEnchere() public {
        uint id = pirate.f10_preparer();
        vm.prank(dan);
        market.placerOffre{value: 1 ether}(id);

        address eve = makeAddr("eve");
        pirate.f10_transferer(id, eve);

        vm.warp(block.timestamp + 2 hours);
        market.cloturerEnchere(id);

        assertEq(_proprietaire(id), dan); // Eve lost the artwork
    }

    function test_F11_autoEnchere() public {
        vm.prank(karim);
        uint id = pirate.f11_autoEnchere{value: 2 ether}();

        (, address best,,,) = market.encheres(id);
        assertEq(best, address(pirate));
        assertEq(_proprietaire(id), address(pirate));
    }

    function test_F12_reentranceLimitee() public {
        _creerOeuvreSara();
        vm.prank(sara);
        market.mettreEnVente(1, 1 ether);

        AttaquantReentrance attaque = new AttaquantReentrance(market);
        vm.expectRevert();
        vm.prank(karim);
        attaque.acheter{value: 1 ether}();
    }
}
