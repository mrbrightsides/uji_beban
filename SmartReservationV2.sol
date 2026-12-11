// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @notice Varian V2: Off-chain deskriptif + bytes32 hash anchoring (packed struct)
contract SmartReservationV2 {
    address public immutable owner;
    address public authorizedVerifier;

    struct CompactBooking {
        address user;       // 20 bytes
        uint64 timestamp;   // 8 bytes
        bool verified;      // 1 byte (total 29 bytes -> 1 storage slot)
        bytes32 metadataHash;
    }

    mapping(bytes32 => CompactBooking) public bookings;

    event BookedCompact(bytes32 indexed bookingIdHash, address indexed user, bytes32 metadataHash, uint64 timestamp);
    event VerifiedCompact(bytes32 indexed bookingIdHash, address indexed verifier);

    constructor(address _verifier) {
        owner = msg.sender;
        authorizedVerifier = _verifier;
    }

    function makeReservationHash(bytes32 bookingIdHash, bytes32 metadataHash) external {
        require(bookingIdHash != bytes32(0), "Invalid hash");
        require(bookings[bookingIdHash].user == address(0), "Booking exists");

        bookings[bookingIdHash] = CompactBooking({
            user: msg.sender,
            timestamp: uint64(block.timestamp),
            verified: false,
            metadataHash: metadataHash
        });

        emit BookedCompact(bookingIdHash, msg.sender, metadataHash, uint64(block.timestamp));
    }

    function verifyBooking(bytes32 bookingIdHash) external {
        require(msg.sender == owner || msg.sender == authorizedVerifier, "Unauthorized verifier");
        require(bookings[bookingIdHash].user != address(0), "Not found");
        bookings[bookingIdHash].verified = true;
        emit VerifiedCompact(bookingIdHash, msg.sender);
    }
}