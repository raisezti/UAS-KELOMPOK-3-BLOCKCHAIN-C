// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

contract HalalCertification {
    address public owner;
    uint256 public productCounter;
    uint256 public certCounter; // untuk auto-generate nomor sertifikat per tahun

    mapping(uint256 => Product) public products;
    mapping(string => HalalCertificate) public certificates;
    mapping(address => bool) public authorizedIssuers;
    mapping(uint256 => string) public productToCertNo;
    mapping(uint256 => bool) public isProductPending;
    mapping(uint256 => bool) public isProductRejected;
    mapping(uint256 => string) public rejectReason;
    uint256[] public allProductIds;

    enum CertificateStatus { Pending, Active, Expired, Revoked }

    struct Product {
        uint256 productId;
        address ownerAddress;
        string productName;
        string category;
        string description;
        uint256 registeredAt;
        bool isRegistered;
    }

    struct HalalCertificate {
        string certificateNumber;
        uint256 productId;
        string issuedBy;
        uint256 issuedAt;
        uint256 expiredAt;
        CertificateStatus status;
        string auditNotes;
    }

    event ProductRegistered(uint256 productId, address owner);
    event CertificateIssued(string certNo, uint256 productId);
    event ProductRejected(uint256 productId, string reason);

    modifier onlyOwner() {
        require(msg.sender == owner, "Bukan owner kontrak");
        _;
    }

    modifier onlyAuthorized() {
        require(authorizedIssuers[msg.sender], "Bukan admin/issuer resmi");
        _;
    }

    constructor() {
        owner = msg.sender;
        authorizedIssuers[msg.sender] = true; // deployer otomatis jadi admin pertama
    }

    // ====== ADMIN MANAGEMENT ======
    function addAuthorizedIssuer(address _issuer) public onlyOwner {
        authorizedIssuers[_issuer] = true;
    }

    function removeAuthorizedIssuer(address _issuer) public onlyOwner {
        authorizedIssuers[_issuer] = false;
    }

    // ====== USER: DAFTAR PRODUK ======
    function registerProduct(
        string memory _name,
        string memory _category,
        string memory _description
    ) public returns (uint256) {
        productCounter++;
        products[productCounter] = Product(
            productCounter,
            msg.sender,
            _name,
            _category,
            _description,
            block.timestamp,
            true
        );
        isProductPending[productCounter] = true;
        allProductIds.push(productCounter);
        emit ProductRegistered(productCounter, msg.sender);
        return productCounter;
    }

    // ====== ADMIN: APPROVE (auto-generate no sertifikat BPJPH/tahun/urutan) ======
    function approveProduct(
        uint256 _productId,
        string memory _issuedBy,
        string memory _auditNotes
    ) public onlyAuthorized returns (string memory) {
        require(isProductPending[_productId], "Produk bukan status pending");

        certCounter++;
        uint256 year = _getYear(block.timestamp);
        string memory certNo = string(
            abi.encodePacked("BPJPH/", _toString(year), "/", _padNumber(certCounter))
        );

        certificates[certNo] = HalalCertificate(
            certNo,
            _productId,
            _issuedBy,
            block.timestamp,
            block.timestamp + 365 days,
            CertificateStatus.Active,
            _auditNotes
        );
        productToCertNo[_productId] = certNo;
        isProductPending[_productId] = false;
        emit CertificateIssued(certNo, _productId);
        return certNo;
    }

    // ====== ADMIN: REJECT (dengan alasan) ======
    function rejectProduct(uint256 _productId, string memory _reason) public onlyAuthorized {
        require(isProductPending[_productId], "Produk bukan status pending");
        isProductPending[_productId] = false;
        isProductRejected[_productId] = true;
        rejectReason[_productId] = _reason;
        emit ProductRejected(_productId, _reason);
    }

    // ====== READ: semua ID produk (dipakai frontend untuk filter milik user / pending admin) ======
    function getAllProductIds() public view returns (uint256[] memory) {
        return allProductIds;
    }

    // ====== READ: verifikasi publik berdasarkan no sertifikat ======
    // Status otomatis jadi Expired kalau sudah lewat expiredAt walau di-storage masih Active.
    function verifyCertificate(string memory _certNo)
        public
        view
        returns (
            string memory productName,
            string memory issuedBy,
            uint256 issuedAt,
            uint256 expiredAt,
            uint8 status
        )
    {
        HalalCertificate memory cert = certificates[_certNo];
        if (bytes(cert.certificateNumber).length == 0) {
            return ("", "", 0, 0, 0);
        }
        Product memory p = products[cert.productId];
        uint8 st = uint8(cert.status);
        if (st == uint8(CertificateStatus.Active) && block.timestamp > cert.expiredAt) {
            st = uint8(CertificateStatus.Expired);
        }
        return (p.productName, cert.issuedBy, cert.issuedAt, cert.expiredAt, st);
    }

    // ====== HELPERS internal ======
    function _toString(uint256 _v) internal pure returns (string memory) {
        if (_v == 0) return "0";
        uint256 temp = _v;
        uint256 digits;
        while (temp != 0) { digits++; temp /= 10; }
        bytes memory buffer = new bytes(digits);
        while (_v != 0) {
            digits -= 1;
            buffer[digits] = bytes1(uint8(48 + (_v % 10)));
            _v /= 10;
        }
        return string(buffer);
    }

    // Padding angka jadi 6 digit, mis. 1 -> "000001"
    function _padNumber(uint256 _v) internal pure returns (string memory) {
        string memory s = _toString(_v);
        bytes memory b = bytes(s);
        uint256 pad = 6 - b.length;
        bytes memory result = new bytes(6);
        for (uint256 i = 0; i < pad; i++) { result[i] = "0"; }
        for (uint256 i = 0; i < b.length; i++) { result[pad + i] = b[i]; }
        return string(result);
    }

    // Estimasi tahun kalender dari unix timestamp (cukup akurat untuk penomoran, bukan untuk presisi tanggal)
    function _getYear(uint256 _timestamp) internal pure returns (uint256) {
        return 1970 + (_timestamp / 31556952); // 31556952 = rata-rata detik per tahun (365.2425 hari)
    }
}