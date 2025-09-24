// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

contract MockERC20 {
    string public name;
    string public symbol;
    uint8 public immutable decimals;
    uint256 public totalSupply;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    constructor(string memory _n, string memory _s, uint8 _d) {
        name = _n; symbol = _s; decimals = _d;
    }

    function approve(address s, uint256 a) external returns (bool) {
        allowance[msg.sender][s] = a; return true;
    }

    function transfer(address to, uint256 a) external returns (bool) {
        _transfer(msg.sender, to, a); return true;
    }

    function transferFrom(address f, address t, uint256 a) external returns (bool) {
        uint256 al = allowance[f][msg.sender]; require(al >= a, "allow");
        if (al != type(uint256).max) allowance[f][msg.sender] = al - a;
        _transfer(f, t, a); return true;
    }

    function mint(address to, uint256 a) external {
        balanceOf[to] += a; totalSupply += a;
    }

    function _transfer(address f, address t, uint256 a) internal {
        require(balanceOf[f] >= a, "bal");
        balanceOf[f] -= a; balanceOf[t] += a;
    }
}
