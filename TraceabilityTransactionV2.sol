// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @notice Varian V2 Traceability: otorisasi penulis + bytes32 hash reference + packed metadata + batch logging
contract TraceabilityTransactionV2 {
    struct CompactTrace {
        address sender;       // 20 bytes
        uint8 txTypeCode;     // 1 byte
        uint64 timestamp;     // 8 bytes (packed 29 bytes)
        bytes32 nodeRefHash;  // 32 bytes
        bytes32 metadataHash; // 32 bytes
        uint128 valueWei;     // 16 bytes
    }

    address public immutable owner;
    mapping(address => bool) public authorizedWriters;
    uint256 public txCounter;
    mapping(uint256 => CompactTrace) public records;

    event TransactionRecordedCompact(
        uint256 indexed id,
        address indexed sender,
        uint8 txTypeCode,
        bytes32 nodeRefHash,
        bytes32 metadataHash,
        uint128 valueWei
    );

    modifier onlyWriter() {
        require(msg.sender == owner || authorizedWriters[msg.sender], "Unauthorized writer");
        _;
    }

    constructor() {
        owner = msg.sender;
        authorizedWriters[msg.sender] = true;
    }

    function recordTransactionHash(
        uint8 txTypeCode,
        bytes32 nodeRefHash,
        uint128 valueWei,
        bytes32 metadataHash
    ) external onlyWriter returns (uint256) {
        txCounter += 1;
        records[txCounter] = CompactTrace({
            sender: msg.sender,
            txTypeCode: txTypeCode,
            timestamp: uint64(block.timestamp),
            nodeRefHash: nodeRefHash,
            metadataHash: metadataHash,
            valueWei: valueWei
        });
        emit TransactionRecordedCompact(txCounter, msg.sender, txTypeCode, nodeRefHash, metadataHash, valueWei);
        return txCounter;
    }

    function recordTransactionsBatch(
        uint8[] calldata txTypeCodes,
        bytes32[] calldata nodeRefHashes,
        uint128[] calldata valuesWei,
        bytes32[] calldata metadataHashes
    ) external onlyWriter returns (uint256 lastId) {
        uint256 len = txTypeCodes.length;
        require(len > 0 && len == nodeRefHashes.length && len == valuesWei.length && len == metadataHashes.length, "Invalid batch");
        uint256 counter = txCounter;
        for (uint256 i = 0; i < len; i++) {
            counter += 1;
            records[counter] = CompactTrace({
                sender: msg.sender,
                txTypeCode: txTypeCodes[i],
                timestamp: uint64(block.timestamp),
                nodeRefHash: nodeRefHashes[i],
                metadataHash: metadataHashes[i],
                valueWei: valuesWei[i]
            });
            emit TransactionRecordedCompact(counter, msg.sender, txTypeCodes[i], nodeRefHashes[i], metadataHashes[i], valuesWei[i]);
        }
        txCounter = counter;
        return counter;
    }
}