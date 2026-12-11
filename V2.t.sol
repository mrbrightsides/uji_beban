// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;
import "../src/TourPackageEscrowV2.sol";
import "../src/MyTourEscrowV2.sol";
import "../src/SmartReservationV2.sol";
import "../src/TraceabilityTransactionV2.sol";
interface Vm { function prank(address) external; function deal(address,uint256) external; function expectRevert(bytes calldata) external; function warp(uint256) external; }
contract Merchant { receive() external payable {} }
contract Reverter { receive() external payable { revert("no"); } }
contract ReMerchant { TourPackageEscrowV2 e; constructor(TourPackageEscrowV2 _e){e=_e;} receive() external payable { e.completeActivity(1, keccak256("re")); } }
contract V2Test {
  Vm constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));
  event log_named_uint(string k, uint v);
  address tourist = address(0xA11CE); address oracle = address(0x0AC1E); address attacker = address(0xBAD);
  function _pkg(address m0) internal returns (TourPackageEscrowV2 e, address payable[] memory ms){
    e = new TourPackageEscrowV2(oracle); ms = new address payable[](3); uint[] memory a = new uint[](3);
    ms[0]=payable(m0); ms[1]=payable(address(new Merchant())); ms[2]=payable(address(new Merchant())); a[0]=a[1]=a[2]=0.03 ether;
    vm.deal(address(this),10 ether); e.setPackage{value:0.09 ether}(tourist,ms,a);
  }
  function test_A2_MyTourV2_executable() public {
    address payable[] memory ms=new address payable[](1); uint96[] memory a=new uint96[](1); ms[0]=payable(address(new Merchant())); a[0]=0.03 ether;
    vm.deal(address(this),1 ether); MyTourEscrowV2 m=new MyTourEscrowV2{value:0.03 ether}(tourist,oracle,1 days,ms,a);
    vm.prank(oracle); m.triggerEvent(0,keccak256("ev1"));
    emit log_named_uint("merchant_paid_wei", ms[0].balance);
  }
  function test_B2_sameEvent_blocked() public {
    (TourPackageEscrowV2 e,) = _pkg(address(new Merchant()));
    vm.prank(oracle); e.completeActivity(0,keccak256("rfid-1"));
    vm.prank(oracle); vm.expectRevert(bytes("Event already processed")); e.completeActivity(1,keccak256("rfid-1"));
  }
  function test_B3_eventId_unbound_freshIdAccepted() public {
    (TourPackageEscrowV2 e,) = _pkg(address(new Merchant()));
    vm.prank(tourist); e.completeActivity(1,keccak256("arbitrary-id-tanpa-bukti"));
    emit log_named_uint("index1_completed_with_unverified_eventId", 1);
  }
  function test_C2_unauthorized_blocked() public {
    (TourPackageEscrowV2 e,) = _pkg(address(new Merchant()));
    vm.prank(attacker); vm.expectRevert(bytes("Unauthorized caller")); e.completeActivity(0,keccak256("x"));
  }
  function test_D2_reentrancy_blocked() public {
    TourPackageEscrowV2 e = new TourPackageEscrowV2(oracle); ReMerchant r = new ReMerchant(e);
    address payable[] memory ms=new address payable[](2); uint[] memory a=new uint[](2); ms[0]=payable(address(r)); ms[1]=payable(address(new Merchant())); a[0]=a[1]=0.03 ether;
    vm.deal(address(this),1 ether); e.setPackage{value:0.06 ether}(tourist,ms,a);
    vm.prank(oracle); vm.expectRevert(bytes("Payout failed")); e.completeActivity(0,keccak256("a"));
    emit log_named_uint("escrow_balance_wei", address(e).balance);
  }
  function test_E2_noRugPull_beforeDeadline() public {
    (TourPackageEscrowV2 e,) = _pkg(address(new Merchant()));
    vm.prank(tourist); vm.expectRevert(bytes("Pending services prevent rug-pull")); e.finalizeJourney();
    vm.prank(tourist); vm.expectRevert(bytes("Journey deadline not reached")); e.claimExpiredRefund();
  }
  function test_E3_expiredRefund_works() public {
    (TourPackageEscrowV2 e,) = _pkg(address(new Merchant()));
    vm.prank(oracle); e.completeActivity(0,keccak256("a"));
    vm.warp(block.timestamp + 7 days); vm.prank(tourist); e.claimExpiredRefund();
    emit log_named_uint("tourist_refund_wei", tourist.balance);
  }
  function test_E4_deadline_race_completeAfterDeadline() public {
    (TourPackageEscrowV2 e,) = _pkg(address(new Merchant()));
    vm.warp(block.timestamp + 8 days);
    vm.prank(oracle); e.completeActivity(0,keccak256("late"));
    emit log_named_uint("completed_after_deadline", 1);
  }
  function test_F2_anyone_setPackage_blocked() public {
    TourPackageEscrowV2 e = new TourPackageEscrowV2(oracle);
    address payable[] memory ms=new address payable[](1); uint[] memory a=new uint[](1); ms[0]=payable(attacker); a[0]=1;
    vm.deal(attacker,1 ether); vm.prank(attacker); vm.expectRevert(bytes("Only owner can initialize")); e.setPackage{value:1}(attacker,ms,a);
  }
  function test_G2_overallocation_blocked() public {
    TourPackageEscrowV2 e = new TourPackageEscrowV2(oracle);
    address payable[] memory ms=new address payable[](2); uint[] memory a=new uint[](2); ms[0]=payable(address(new Merchant())); ms[1]=payable(address(new Merchant())); a[0]=a[1]=0.05 ether;
    vm.deal(address(this),1 ether); vm.expectRevert(bytes("Allocation != deposit")); e.setPackage{value:0.06 ether}(tourist,ms,a);
  }
  function test_H2_trace_unauthorized_blocked() public {
    TraceabilityTransactionV2 t = new TraceabilityTransactionV2();
    vm.prank(attacker); vm.expectRevert(bytes("Unauthorized writer")); t.recordTransactionHash(1,bytes32(0),999 ether,bytes32(0));
  }
  function test_I_disputeIsolated_TourPackageV2() public {
    (TourPackageEscrowV2 e,) = _pkg(address(new Merchant()));
    vm.prank(tourist); e.raiseDispute(0,keccak256("x"));
    vm.prank(oracle); vm.expectRevert(bytes("Milestone disputed")); e.completeActivity(0,keccak256("a"));
    vm.prank(oracle); e.completeActivity(1,keccak256("b"));
    e.dismissDispute(0);
    vm.prank(tourist); vm.expectRevert(bytes("Dispute limit reached for milestone")); e.raiseDispute(0,keccak256("y"));
    vm.prank(oracle); e.completeActivity(0,keccak256("c"));
    emit log_named_uint("escrow_left_wei", address(e).balance);
  }
  function test_I2_disputeWindow_refundAfterDeadline() public {
    (TourPackageEscrowV2 e,) = _pkg(address(new Merchant()));
    vm.prank(tourist); e.raiseDispute(0,keccak256("x"));
    vm.warp(block.timestamp + 7 days);
    vm.prank(tourist); e.claimExpiredRefund(); // refunds 1 dan 2, milestone 0 masih dalam jendela sengketa
    emit log_named_uint("refund_partial_wei", tourist.balance);
    emit log_named_uint("finalized_after_partial", e.finalized()?1:0);
    vm.prank(tourist); vm.expectRevert(bytes("Only active disputes within window")); e.claimExpiredRefund();
    vm.warp(block.timestamp + 14 days);
    vm.prank(tourist); e.claimExpiredRefund();
    emit log_named_uint("refund_total_wei", tourist.balance);
    emit log_named_uint("finalized", e.finalized()?1:0);
  }
  function test_J_disputeResolved_MyTourV2() public {
    address payable[] memory ms=new address payable[](1); uint96[] memory a=new uint96[](1); ms[0]=payable(address(new Merchant())); a[0]=0.03 ether;
    vm.deal(address(this),1 ether); MyTourEscrowV2 m=new MyTourEscrowV2{value:0.03 ether}(tourist,oracle,1 days,ms,a);
    vm.prank(tourist); m.raiseDispute(keccak256("x"));
    vm.prank(oracle); vm.expectRevert(bytes("Escrow disputed")); m.triggerEvent(0,keccak256("e"));
    vm.prank(oracle); m.resolveDispute(0,false);
    emit log_named_uint("merchant_after_resolve_wei", ms[0].balance);
    vm.prank(tourist); vm.expectRevert(bytes("Dispute limit reached")); m.raiseDispute(keccak256("y"));
  }
  function test_J2_disputeTimeout_MyTourV2() public {
    address payable[] memory ms=new address payable[](1); uint96[] memory a=new uint96[](1); ms[0]=payable(address(new Merchant())); a[0]=0.03 ether;
    vm.deal(address(this),1 ether); MyTourEscrowV2 m=new MyTourEscrowV2{value:0.03 ether}(tourist,oracle,1 days,ms,a);
    vm.prank(tourist); m.raiseDispute(keccak256("x"));
    vm.warp(block.timestamp + 2 days);
    vm.prank(tourist); vm.expectRevert(bytes("Resolve dispute first")); m.finalize();
    vm.warp(block.timestamp + 14 days);
    vm.prank(tourist); m.finalize();
    emit log_named_uint("tourist_got_wei", tourist.balance);
    emit log_named_uint("merchant_wei", ms[0].balance);
  }
  function test_K_batchDoS_revertingMerchant() public {
    (TourPackageEscrowV2 e,) = _pkg(address(new Reverter()));
    uint[] memory idx=new uint[](2); bytes32[] memory ev=new bytes32[](2); idx[0]=0; idx[1]=1; ev[0]=keccak256("a"); ev[1]=keccak256("b");
    vm.prank(oracle); vm.expectRevert(bytes("Payout failed")); e.completeActivitiesBatch(idx,ev);
  }
  function test_L_reservationV2_openWrite_squat() public {
    SmartReservationV2 s = new SmartReservationV2(oracle); bytes32 id=keccak256("BK-1");
    vm.prank(attacker); s.makeReservationHash(id,bytes32(uint256(1)));
    vm.prank(tourist); vm.expectRevert(bytes("Booking exists")); s.makeReservationHash(id,bytes32(uint256(2)));
  }
}
