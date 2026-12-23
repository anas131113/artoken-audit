// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

contract ArtToken {
    struct Oeuvre {
        address createur;
        address proprietaire;
        string uriMetadonnees;
        uint prixVente;
        uint redevancePourcent;
        bool estEnVente;
        bool estEnEnchere;
    }

    struct Enchere {
        uint montantMax;
        address plusEncherisseur;
        uint dateFin;
        uint prixReserve;
        bool cloturee;
    }

    address public proprietairePlateforme;
    uint public fraisPlateformePourcent = 5;
    uint public prochainId = 1;

    uint public constant FRAIS_MAX = 10;      // F5: fee limit
    uint public constant REDEVANCE_MAX = 10;  // F7: royalty limit

    mapping(uint => Oeuvre) public oeuvres;
    mapping(uint => Enchere) public encheres;
    mapping(uint => address[]) public historiquesProprietaires;
    mapping(address => uint) public soldes;   // F8, F9: money to withdraw

    event OeuvreCreee(uint idOeuvre, address createur, string uri);
    event MiseEnVente(uint idOeuvre, uint prix);
    event AchatEffectue(uint idOeuvre, address acheteur, uint montant);
    event EnchereLancee(uint idOeuvre, uint dateFin, uint prixReserve);
    event NouvelleOffre(uint idOeuvre, address encherisseur, uint montant);
    event EnchereTerminee(uint idOeuvre, address gagnant, uint montant);
    event RedevanceVersee(uint idOeuvre, address createur, uint montant);
    event Retrait(address compte, uint montant);

    // F1, F5, F6
    modifier seulementAdmin() {
        require(msg.sender == proprietairePlateforme, "Pas admin");
        _;
    }

    // F2, F4
    modifier seulementProprietaire(uint id) {
        require(oeuvres[id].proprietaire == msg.sender, "Pas proprietaire");
        _;
    }

    // F10
    modifier pasEnEnchere(uint id) {
        require(!oeuvres[id].estEnEnchere, "Enchere active");
        _;
    }

    constructor() {
        proprietairePlateforme = msg.sender;
    }

    function creerOeuvre(string memory uri, uint redevancePourcent) external returns (uint) {
        require(redevancePourcent <= REDEVANCE_MAX, "Redevance trop elevee"); // F7
        uint id = prochainId++;
        oeuvres[id] = Oeuvre(msg.sender, msg.sender, uri, 0, redevancePourcent, false, false);
        historiquesProprietaires[id].push(msg.sender);
        emit OeuvreCreee(id, msg.sender, uri);
        return id;
    }

    function mettreEnVente(uint id, uint prix) external seulementProprietaire(id) pasEnEnchere(id) {
        require(prix > 0, "Prix nul");
        oeuvres[id].prixVente = prix;
        oeuvres[id].estEnVente = true;
        emit MiseEnVente(id, prix);
    }

    function acheterOeuvre(uint id) external payable {
        Oeuvre storage oeuvre = oeuvres[id];
        require(oeuvre.estEnVente, "Oeuvre pas en vente");
        require(msg.value == oeuvre.prixVente, "Montant incorrect");

        address vendeur = oeuvre.proprietaire; // F3: remember the real seller
        _changerProprietaire(id, msg.sender);  // F12: update first
        _repartir(id, vendeur, msg.value);
        emit AchatEffectue(id, msg.sender, msg.value);
    }

    function lancerEnchere(uint id, uint prixReserve, uint dureeHeures)
        external seulementProprietaire(id) pasEnEnchere(id)
    {
        require(!oeuvres[id].estEnVente, "Deja en vente");
        require(dureeHeures > 0, "Duree nulle");
        oeuvres[id].estEnEnchere = true;
        uint dateFin = block.timestamp + dureeHeures * 1 hours;
        encheres[id] = Enchere(0, address(0), dateFin, prixReserve, false);
        emit EnchereLancee(id, dateFin, prixReserve);
    }

    function placerOffre(uint id) external payable {
        Enchere storage enchere = encheres[id];
        require(block.timestamp < enchere.dateFin, "Enchere terminee");
        require(msg.sender != oeuvres[id].proprietaire, "Proprietaire interdit"); // F11
        require(msg.value > enchere.montantMax, "Enchere insuffisante");

        // F8: we don't send the refund, we record it
        if (enchere.plusEncherisseur != address(0)) {
            soldes[enchere.plusEncherisseur] += enchere.montantMax;
        }
        enchere.montantMax = msg.value;
        enchere.plusEncherisseur = msg.sender;
        emit NouvelleOffre(id, msg.sender, msg.value);
    }

    function cloturerEnchere(uint id) external {
        Enchere storage enchere = encheres[id];
        require(oeuvres[id].estEnEnchere, "Pas d'enchere");
        require(block.timestamp >= enchere.dateFin, "Enchere en cours");
        require(!enchere.cloturee, "Deja cloturee");

        enchere.cloturee = true;
        oeuvres[id].estEnEnchere = false;

        address gagnant = enchere.plusEncherisseur;
        if (gagnant == address(0)) return;

        if (enchere.montantMax >= enchere.prixReserve) {
            address vendeur = oeuvres[id].proprietaire;
            _changerProprietaire(id, gagnant);
            _repartir(id, vendeur, enchere.montantMax);
            emit EnchereTerminee(id, gagnant, enchere.montantMax);
        } else {
            soldes[gagnant] += enchere.montantMax; // reserve not reached
        }
    }

    function transfererOeuvre(uint id, address nouveau)
        external seulementProprietaire(id) pasEnEnchere(id)
    {
        require(nouveau != address(0), "Adresse nulle");
        _changerProprietaire(id, nouveau);
    }

    // F8, F9: each user takes his own money
    function retirerGains() external {
        uint montant = soldes[msg.sender];
        require(montant > 0, "Rien a retirer");
        soldes[msg.sender] = 0; // update BEFORE sending
        (bool ok, ) = payable(msg.sender).call{value: montant}("");
        require(ok, "Echec envoi");
        emit Retrait(msg.sender, montant);
    }

    function modifierFrais(uint nouveau) external seulementAdmin {
        require(nouveau <= FRAIS_MAX, "Frais trop eleves");
        fraisPlateformePourcent = nouveau;
    }

    function modifierProprietaire(address nouveau) external seulementAdmin {
        require(nouveau != address(0), "Adresse nulle");
        proprietairePlateforme = nouveau;
    }

    // F1: the admin only gets the platform's own fees
    function retirerFondsPlateforme() external seulementAdmin {
        uint montant = soldes[address(this)];
        require(montant > 0, "Rien a retirer");
        soldes[address(this)] = 0;
        (bool ok, ) = payable(msg.sender).call{value: montant}("");
        require(ok, "Echec envoi");
        emit Retrait(msg.sender, montant);
    }    

    function _changerProprietaire(uint id, address nouveau) internal {
        oeuvres[id].proprietaire = nouveau;
        oeuvres[id].estEnVente = false;
        historiquesProprietaires[id].push(nouveau);
    }

    function _repartir(uint id, address vendeur, uint montant) internal {
        Oeuvre storage oeuvre = oeuvres[id];
        uint frais = (montant * fraisPlateformePourcent) / 100;
        uint redevance = (montant * oeuvre.redevancePourcent) / 100;

        soldes[address(this)] += frais;
        soldes[oeuvre.createur] += redevance;
        soldes[vendeur] += montant - frais - redevance;
        emit RedevanceVersee(id, oeuvre.createur, redevance);
    }
}
