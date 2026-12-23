// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import {Test} from "forge-std/Test.sol";
import {ArtToken} from "../src/ArtToken_Securise.sol";
import {ArtToken as Ancien} from "../src/ArtToken_vulnerable.sol";
import {AttaquantPrincipal, Attaquant, AttaquantReentrance} from "../src/ArtToken_Attaquant.sol";

contract SecuriseTest is Test {
    ArtToken market;
    AttaquantPrincipal pirate;
    address karim = makeAddr("karim");
    address sara = makeAddr("sara");
    address dan = makeAddr("dan");

    function setUp() public {
        market = new ArtToken();
        vm.deal(address(market), 10 ether);
        pirate = new AttaquantPrincipal(_cible());
        vm.deal(karim, 2 ether);
        vm.deal(sara, 2 ether);
        vm.deal(dan, 2 ether);
        vm.prank(sara);
        market.creerOeuvre("art1", 10); // artwork 1
    }

    receive() external payable {}

    function _vendre() internal {
        vm.prank(sara);
        market.mettreEnVente(1, 1 ether);
    }

    function _enchere() internal {
        vm.prank(sara);
        market.lancerEnchere(1, 0, 1);
    }

    function _proprietaire(uint id) internal view returns (address owner) {
        (, owner,,,,,) = market.oeuvres(id);
    }

    // Same attack contracts as before, aimed at the new market
    function _cible() internal view returns (Ancien) {
        return Ancien(payable(address(market)));
    }

    function test_F1() public {
        vm.expectRevert("Pas admin");
        vm.prank(karim);
        pirate.f1_viderFonds();
    }

    function test_F2() public {
        vm.expectRevert("Pas proprietaire");
        vm.prank(karim);
        pirate.f2_vendreOeuvreDesAutres{value: 1}(1);
    }

    function test_F3() public {
        _vendre();
        vm.prank(karim);
        pirate.f3_acheterRembourse{value: 1 ether}(1);
        assertEq(market.soldes(sara), 0.95 ether);
        assertEq(market.soldes(address(pirate)), 0);
        assertEq(address(pirate).balance, 0);
    }

    function test_F4() public {
        vm.expectRevert("Pas proprietaire");
        vm.prank(karim);
        pirate.f4_volerOeuvre(1);
    }

    function test_F5() public {
        vm.expectRevert("Pas admin");
        vm.prank(karim);
        pirate.f5_bloquerVentes();

        vm.expectRevert("Frais trop eleves"); // even the admin
        market.modifierFrais(200);
    }

    function test_F6() public {
        vm.expectRevert("Pas admin");
        vm.prank(karim);
        pirate.f6_prendrePlateforme();
    }

    function test_F7() public {
        vm.expectRevert("Redevance trop elevee");
        pirate.f7_redevanceAbusive();
    }

    function test_F8() public {
        _enchere();
        Attaquant attaque = new Attaquant(_cible());
        vm.prank(karim);
        attaque.bloquerEnchere{value: 1 ether}(1);

        vm.prank(dan);
        market.placerOffre{value: 2 ether}(1);
        assertEq(market.soldes(address(attaque)), 1 ether);
    }

    function test_F9() public {
        Attaquant attaque = new Attaquant(_cible());
        attaque.piegerEnchere(); // artwork 2
        vm.prank(dan);
        market.placerOffre{value: 1 ether}(2);

        vm.warp(block.timestamp + 2 hours);
        market.cloturerEnchere(2);
        assertEq(_proprietaire(2), dan);
    }

    function test_F10() public {
        uint id = pirate.f10_preparer();
        vm.expectRevert("Enchere active");
        pirate.f10_transferer(id, karim);
    }

    function test_F11() public {
        vm.expectRevert("Proprietaire interdit");
        vm.prank(karim);
        pirate.f11_autoEnchere{value: 1 ether}();
    }

    function test_F12() public {
        _vendre();
        AttaquantReentrance attaque = new AttaquantReentrance(_cible());
        vm.prank(karim);
        attaque.acheter{value: 1 ether}(); // a normal purchase, nothing more
        assertEq(_proprietaire(1), address(attaque));
        assertEq(market.soldes(sara), 0.95 ether);
    }

    function test_retraitsNormaux() public {
        _vendre();
        vm.prank(dan);
        market.acheterOeuvre{value: 1 ether}(1);

        vm.prank(sara);
        market.retirerGains();
        assertEq(sara.balance, 2.95 ether);

        uint avant = address(this).balance;
        market.retirerFondsPlateforme();
        assertEq(address(this).balance - avant, 0.05 ether);
    }
}
