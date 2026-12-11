// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @notice Varian V2 TourPackageEscrow: Invarian alokasi, owner-only setPackage, cegah rug-pull sebelum tenggat + claimExpiredRefund() pasca-deadline, sengketa terisolasi per-milestone (maks 1x sengketa wisatawan per milestone), RBAC, ReentrancyGuard, idempotensi eventId, & batching
contract TourPackageEscrowV2 {
    struct ActivityService {
        address payable merchant; // 20 bytes
        uint88 allocation;        // 11 bytes (kapasitas > 300 juta ETH)
        uint8 flags;              //  1 byte  (bitmask status: total 32 bytes = 1 slot)
    }

    uint8 private constant FLAG_COMPLETED = 1;
    uint8 private constant FLAG_REFUNDED = 2;
    uint8 private constant FLAG_DISPUTED = 4;
    uint8 private constant FLAG_DISPUTE_USED = 8;

    uint64 public constant DEFAULT_JOURNEY_DURATION = 7 days;
    uint64 public constant DISPUTE_RESOLUTION_WINDOW = 14 days;

    address public immutable owner;
    address public tourist;
    address public authorizedOracle;
    uint64 public journeyDeadline;
    bool public initialized;
    bool public finalized;
    uint256 private locked = 1;

    ActivityService[] public activities;
    mapping(bytes32 => bool) public processedEvents;
    mapping(uint256 => uint64) public milestoneDisputeDeadlines;

    event PackageInitialized(
        address indexed tourist,
        uint256 serviceCount,
        uint256 totalDeposited,
        uint64 journeyDeadline
    );
    event ActivityCompleted(uint256 indexed index, bytes32 indexed eventId, address indexed merchant, uint256 amount);
    event DisputeRaised(uint256 indexed index, address indexed caller, bytes32 reasonHash, uint64 disputeDeadline);
    event DisputeDismissed(uint256 indexed index);
    event DisputeResolved(uint256 indexed index, bool refundedToTourist, uint256 amount);
    event ExpiredServicesRefunded(address indexed tourist, uint256 refundAmount, uint256 refundedServices);
    event JourneyFinalized(address indexed tourist, uint256 residualRefund);

    modifier nonReentrant() {
        require(locked == 1, "ReentrancyGuard: reentrant call");
        locked = 2;
        _;
        locked = 1;
    }

    constructor(address _authorizedOracle) {
        owner = msg.sender;
        authorizedOracle = _authorizedOracle;
    }

    function setPackage(
        address _tourist,
        address payable[] calldata _merchants,
        uint256[] calldata _amounts
    ) external payable {
        _initPackage(_tourist, _merchants, _amounts, DEFAULT_JOURNEY_DURATION);
    }

    function setPackageWithDeadline(
        address _tourist,
        address payable[] calldata _merchants,
        uint256[] calldata _amounts,
        uint64 _durationSeconds
    ) external payable {
        require(_durationSeconds > 0, "Invalid duration");
        _initPackage(_tourist, _merchants, _amounts, _durationSeconds);
    }

    function _initPackage(
        address _tourist,
        address payable[] calldata _merchants,
        uint256[] calldata _amounts,
        uint64 _durationSeconds
    ) internal {
        require(msg.sender == owner || msg.sender == authorizedOracle, "Only owner can initialize");
        require(!initialized, "Already initialized");
        require(_tourist != address(0), "Invalid tourist");
        require(_merchants.length == _amounts.length && _merchants.length > 0, "Invalid package");

        tourist = _tourist;
        initialized = true;
        journeyDeadline = uint64(block.timestamp) + _durationSeconds;

        uint256 totalAllocated = 0;
        for (uint256 i = 0; i < _merchants.length; i++) {
            require(_merchants[i] != address(0), "Invalid merchant");
            require(_amounts[i] <= type(uint88).max, "Amount overflow");
            totalAllocated += _amounts[i];
            activities.push(ActivityService({
                merchant: _merchants[i],
                allocation: uint88(_amounts[i]),
                flags: 0
            }));
        }
        require(totalAllocated == msg.value, "Allocation != deposit");
        emit PackageInitialized(_tourist, _merchants.length, msg.value, journeyDeadline);
    }

    function completeActivity(uint256 index, bytes32 eventId) external nonReentrant {
        require(msg.sender == tourist || msg.sender == authorizedOracle, "Unauthorized caller");
        require(initialized && !finalized, "Escrow not active");
        require(!processedEvents[eventId], "Event already processed");
        require(index < activities.length, "Invalid index");

        ActivityService storage act = activities[index];
        uint8 f = act.flags;
        require((f & FLAG_DISPUTED) == 0, "Milestone disputed");
        require((f & (FLAG_COMPLETED | FLAG_REFUNDED)) == 0, "Activity already settled");

        processedEvents[eventId] = true;
        act.flags = f | FLAG_COMPLETED;

        uint256 payout = uint256(act.allocation);
        (bool ok, ) = act.merchant.call{value: payout}("");
        require(ok, "Payout failed");

        emit ActivityCompleted(index, eventId, act.merchant, payout);
    }

    function completeActivitiesBatch(
        uint256[] calldata indices,
        bytes32[] calldata eventIds
    ) external nonReentrant {
        require(msg.sender == tourist || msg.sender == authorizedOracle, "Unauthorized caller");
        require(initialized && !finalized, "Escrow not active");
        require(indices.length == eventIds.length && indices.length > 0, "Invalid batch");

        for (uint256 i = 0; i < indices.length; i++) {
            uint256 idx = indices[i];
            bytes32 evId = eventIds[i];
            require(!processedEvents[evId], "Event already processed");
            require(idx < activities.length, "Invalid index");

            ActivityService storage act = activities[idx];
            uint8 f = act.flags;
            require((f & FLAG_DISPUTED) == 0, "Milestone disputed");
            require((f & (FLAG_COMPLETED | FLAG_REFUNDED)) == 0, "Activity already settled");

            processedEvents[evId] = true;
            act.flags = f | FLAG_COMPLETED;

            uint256 payout = uint256(act.allocation);
            (bool ok, ) = act.merchant.call{value: payout}("");
            require(ok, "Payout failed");

            emit ActivityCompleted(idx, evId, act.merchant, payout);
        }
    }

    /// @notice Penyelesaian normal sebelum tenggat: menolak rug-pull bila masih ada layanan belum selesai/direfund
    function finalizeJourney() external nonReentrant {
        require(msg.sender == tourist || msg.sender == owner || msg.sender == authorizedOracle, "Unauthorized");
        require(initialized && !finalized, "Invalid state");
        for (uint256 i = 0; i < activities.length; i++) {
            require((activities[i].flags & (FLAG_COMPLETED | FLAG_REFUNDED)) != 0, "Pending services prevent rug-pull");
        }
        finalized = true;
        uint256 remain = address(this).balance;
        if (remain > 0) {
            (bool ok, ) = payable(tourist).call{value: remain}("");
            require(ok, "Refund failed");
        }
        emit JourneyFinalized(tourist, remain);
    }

    /// @notice Mekanisme liveness pasca-tenggat: merefund layanan yang belum selesai (tanpa terblokir sengketa milestone lain), sekaligus membuka dana sengketa bila batas waktu arbitrase lewat
    function claimExpiredRefund() external nonReentrant {
        require(msg.sender == tourist || msg.sender == owner || msg.sender == authorizedOracle, "Unauthorized");
        require(initialized && !finalized, "Invalid state");
        require(block.timestamp >= journeyDeadline, "Journey deadline not reached");

        uint256 refundAmount = 0;
        uint256 refundedCount = 0;
        bool allSettled = true;

        for (uint256 i = 0; i < activities.length; i++) {
            ActivityService storage act = activities[i];
            uint8 f = act.flags;
            if ((f & (FLAG_COMPLETED | FLAG_REFUNDED)) == 0) {
                if ((f & FLAG_DISPUTED) == 0 || block.timestamp >= milestoneDisputeDeadlines[i]) {
                    act.flags = (f & ~FLAG_DISPUTED) | FLAG_REFUNDED;
                    milestoneDisputeDeadlines[i] = 0;
                    refundAmount += uint256(act.allocation);
                    refundedCount += 1;
                } else {
                    allSettled = false;
                }
            }
        }

        require(refundedCount > 0 || allSettled, "Only active disputes within window");
        if (allSettled) {
            finalized = true;
        }

        uint256 bal = address(this).balance;
        uint256 payout = refundAmount <= bal ? refundAmount : bal;
        if (payout > 0) {
            (bool ok, ) = payable(tourist).call{value: payout}("");
            require(ok, "Refund failed");
        }
        emit ExpiredServicesRefunded(tourist, payout, refundedCount);
    }

    /// @notice Sengketa terisolasi pada 1 milestone saja (wisatawan maks 1x per milestone agar tidak membekukan escrow berulang kali)
    function raiseDispute(uint256 index, bytes32 reasonHash) external {
        require(msg.sender == tourist || msg.sender == authorizedOracle, "Unauthorized");
        require(initialized && !finalized, "Already finalized");
        require(index < activities.length, "Invalid index");

        ActivityService storage act = activities[index];
        uint8 f = act.flags;
        require((f & (FLAG_COMPLETED | FLAG_REFUNDED)) == 0, "Activity already settled");
        require((f & FLAG_DISPUTED) == 0, "Milestone already disputed");
        if (msg.sender == tourist) {
            require((f & FLAG_DISPUTE_USED) == 0, "Dispute limit reached for milestone");
            f |= FLAG_DISPUTE_USED;
        }

        act.flags = f | FLAG_DISPUTED;
        uint64 dDeadline = uint64(block.timestamp) + DISPUTE_RESOLUTION_WINDOW;
        milestoneDisputeDeadlines[index] = dDeadline;
        emit DisputeRaised(index, msg.sender, reasonHash, dDeadline);
    }

    /// @notice Arbitrator menolak sengketa yang tidak berdasar sehingga milestone dapat berlanjut tanpa memungkinkan wisatawan menggugat ulang milestone sama
    function dismissDispute(uint256 index) external {
        require(msg.sender == owner || msg.sender == authorizedOracle, "Only arbitrator");
        require(initialized && !finalized, "Escrow not active");
        require(index < activities.length, "Invalid index");

        ActivityService storage act = activities[index];
        uint8 f = act.flags;
        require((f & FLAG_DISPUTED) != 0, "No active dispute on milestone");

        act.flags = f & ~FLAG_DISPUTED;
        milestoneDisputeDeadlines[index] = 0;
        emit DisputeDismissed(index);
    }

    function resolveDisputeRefund(uint256 index, bool refundToTourist) external nonReentrant {
        require(msg.sender == owner || msg.sender == authorizedOracle, "Only arbitrator");
        require(initialized && !finalized, "Escrow not active");
        require(index < activities.length, "Invalid index");

        ActivityService storage act = activities[index];
        uint8 f = act.flags;
        require((f & FLAG_DISPUTED) != 0, "No active dispute on milestone");
        require((f & (FLAG_COMPLETED | FLAG_REFUNDED)) == 0, "Activity already settled");

        milestoneDisputeDeadlines[index] = 0;
        uint256 amount = uint256(act.allocation);
        if (refundToTourist) {
            act.flags = (f & ~FLAG_DISPUTED) | FLAG_REFUNDED;
            (bool ok, ) = payable(tourist).call{value: amount}("");
            require(ok, "Refund failed");
        } else {
            act.flags = (f & ~FLAG_DISPUTED) | FLAG_COMPLETED;
            (bool ok, ) = act.merchant.call{value: amount}("");
            require(ok, "Payout failed");
        }
        emit DisputeResolved(index, refundToTourist, amount);
    }

    function activityCount() external view returns (uint256) {
        return activities.length;
    }
}