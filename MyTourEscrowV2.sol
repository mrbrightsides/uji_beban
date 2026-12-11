// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @notice Varian V2 MyTourEscrow: RBAC, idempotensi eventId, ReentrancyGuard, resolusi sengketa & batas waktu sengketa (anti-lockup)
contract MyTourEscrowV2 {
    struct Service {
        address payable merchant;
        uint96 amount;
        bool paid;
    }

    uint64 public constant DISPUTE_RESOLUTION_WINDOW = 14 days;

    address public immutable tourist;
    address public immutable authorizedVerifier;
    uint64 public immutable endTime;
    bool public disputed;
    bool public finalized;
    bool public disputeUsed;
    uint64 public disputeDeadline;
    uint256 private locked = 1;

    Service[] public services;
    mapping(bytes32 => bool) public processedEvents;

    event ServicePaid(uint256 indexed serviceIndex, bytes32 indexed eventId, address indexed merchant, uint256 amount);
    event DisputeRaised(address indexed caller, bytes32 reasonHash, uint64 disputeDeadline);
    event DisputeResolved(uint256 indexed serviceIndex, bool refundedToTourist, uint256 amount);
    event Finalized(address indexed tourist, uint256 refundAmount);

    modifier nonReentrant() {
        require(locked == 1, "ReentrancyGuard: reentrant call");
        locked = 2;
        _;
        locked = 1;
    }

    modifier onlyVerifier() {
        require(msg.sender == authorizedVerifier, "Unauthorized verifier");
        _;
    }

    constructor(
        address _tourist,
        address _authorizedVerifier,
        uint64 _durationSeconds,
        address payable[] memory _merchants,
        uint96[] memory _amounts
    ) payable {
        require(_tourist != address(0) && _authorizedVerifier != address(0), "Invalid actor");
        require(_merchants.length == _amounts.length, "Length mismatch");
        uint256 total = 0;
        for (uint256 i = 0; i < _amounts.length; i++) {
            require(_merchants[i] != address(0), "Invalid merchant");
            total += _amounts[i];
            services.push(Service({
                merchant: _merchants[i],
                amount: _amounts[i],
                paid: false
            }));
        }
        require(total == msg.value, "Allocation != deposit");
        tourist = _tourist;
        authorizedVerifier = _authorizedVerifier;
        endTime = uint64(block.timestamp) + _durationSeconds;
    }

    function triggerEvent(uint256 serviceIndex, bytes32 eventId) external onlyVerifier nonReentrant {
        require(!finalized, "Already finalized");
        require(!disputed, "Escrow disputed");
        require(!processedEvents[eventId], "Event already processed");
        require(serviceIndex < services.length, "Invalid index");

        Service storage svc = services[serviceIndex];
        require(!svc.paid, "Already paid");

        // Checks-Effects-Interactions
        processedEvents[eventId] = true;
        svc.paid = true;

        uint256 payout = svc.amount;
        (bool ok, ) = svc.merchant.call{value: payout}("");
        require(ok, "Transfer failed");

        emit ServicePaid(serviceIndex, eventId, svc.merchant, payout);
    }

    function raiseDispute(bytes32 reasonHash) external {
        require(msg.sender == tourist || msg.sender == authorizedVerifier, "Unauthorized");
        require(!finalized, "Already finalized");
        require(!disputed, "Already disputed");
        if (msg.sender == tourist) {
            require(!disputeUsed, "Dispute limit reached");
            disputeUsed = true;
        }
        disputed = true;
        disputeDeadline = uint64(block.timestamp) + DISPUTE_RESOLUTION_WINDOW;
        emit DisputeRaised(msg.sender, reasonHash, disputeDeadline);
    }

    /// @notice Verifier menyelesaikan sengketa layanan tertunda (refund ke wisatawan atau payout ke merchant) dan membuka blokir escrow
    function resolveDispute(uint256 serviceIndex, bool refundToTourist) external onlyVerifier nonReentrant {
        require(!finalized, "Already finalized");
        require(disputed, "No active dispute");
        require(serviceIndex < services.length, "Invalid index");

        Service storage svc = services[serviceIndex];
        require(!svc.paid, "Already paid");

        svc.paid = true;
        disputed = false;
        disputeDeadline = 0;

        uint256 amount = svc.amount;
        address recipient = refundToTourist ? tourist : svc.merchant;
        (bool ok, ) = payable(recipient).call{value: amount}("");
        require(ok, "Dispute settlement failed");

        emit DisputeResolved(serviceIndex, refundToTourist, amount);
    }

    /// @notice Finalisasi pasca-masa perjalanan; bila sengketa melewati disputeDeadline tanpa resolusi, dana tetap dapat dikembalikan agar tidak terkunci permanen
    function finalize() external nonReentrant {
        require(msg.sender == tourist || msg.sender == authorizedVerifier, "Unauthorized finalizer");
        require(!finalized, "Already finalized");
        require(block.timestamp >= endTime, "Trip not ended");
        require(!disputed || block.timestamp >= disputeDeadline, "Resolve dispute first");

        finalized = true;
        disputed = false;
        disputeDeadline = 0;

        uint256 balance = address(this).balance;
        if (balance > 0) {
            (bool ok, ) = payable(tourist).call{value: balance}("");
            require(ok, "Refund failed");
        }
        emit Finalized(tourist, balance);
    }
}