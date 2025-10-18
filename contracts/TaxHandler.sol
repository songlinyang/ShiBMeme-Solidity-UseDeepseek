// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ITaxHandler} from "./interfaces/ITaxHandler.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "hardhat/console.sol" ;
/**
 * @title 税务处理器合约
 * @dev 负责处理代币交易的税费计算、分配和管理
 * 支持买入税、卖出税、转账税，可配置税率和税务钱包
 * 支持费用排除地址和流动性提供者免税功能
 */
contract TaxHandler is ITaxHandler, Ownable {
    // 税务配置结构体，存储税率相关参数
    TaxInfo private _taxConfig;
    
    // 费用排除地址映射，标记哪些地址免收交易费用
    mapping(address => bool) private _isExcludedFromFee;

    mapping(address => bool) public authorizedContracts;

    
    // 代币合约引用，用于与主代币合约交互
    IERC20 public token;

    // LP地址映射 - 流动性提供者不征税，标记流动性提供者地址
    mapping(address => bool) private _isLiquidityProvider;

    /**
     * @dev 构造函数，初始化税务处理器
     * @param _token 代币合约地址
     * @param _buyTax 买入税率（基于10000，例如100表示1%）
     * @param _sellTax 卖出税率（基于10000，例如100表示1%）
     * @param _transferTax 转账税率（基于10000，例如100表示1%）
     * @param _taxWallet 税务钱包地址，用于接收税费
     */
    constructor(
        address _token,
        uint256 _buyTax,
        uint256 _sellTax,
        uint256 _transferTax,
        address _taxWallet
    ) Ownable(msg.sender) {
        // 设置代币合约引用
        token = IERC20(_token);
        
        // 初始化税务配置
        _taxConfig = TaxInfo({
            buyTax: _buyTax,
            sellTax: _sellTax,
            transferTax: _transferTax,
            taxWallet: _taxWallet,
            taxEnabled: true
        });

        // 默认排除所有者和税务钱包从费用中
        _isExcludedFromFee[owner()] = true;
        _isExcludedFromFee[_taxWallet] = true;
    }

    /**
     * @dev 获取当前税务配置信息
     * @return TaxInfo 包含所有税务参数的配置信息
     */
    function getTaxConfig() external view override returns (TaxInfo memory) {
        return _taxConfig;
    }

    /**
     * @dev 计算交易税费
     * @param from 发送方地址
     * @param to 接收方地址
     * @param amount 交易金额
     * @param uniswapPair Uniswap交易对地址，用于判断交易类型
     * @return 计算出的税费金额，如果免税则返回0
     * 
     * 实现逻辑：
     * 1. 检查是否启用税费、地址是否被排除费用、是否为LP交易
     * 2. 根据交易方向判断交易类型（买入、卖出、普通转账）
     * 3. 应用对应的税率计算税费
     */
    function calculateTax(
        address from,
        address to,
        uint256 amount,
        address uniswapPair
    ) external view override returns (uint256) {
        // 检查是否免税条件：税费未启用、发送方或接收方被排除费用、LP交易
        if (!_taxConfig.taxEnabled || 
            _isExcludedFromFee[from] || 
            _isExcludedFromFee[to] ||
            _isLiquidityProvider[from] ||
            _isLiquidityProvider[to]) {
            return 0;
        }

        // 根据交易类型计算税率
        if (from == uniswapPair) {
            // 买入交易 - 普通用户从交易所购买代币
            return amount * _taxConfig.buyTax / 10000;
        } else if (to == uniswapPair) {
            // 卖出交易 - 普通用户向交易所卖出代币
            return amount * _taxConfig.sellTax / 10000;
        } else {
            // 普通转账 - 用户之间的代币转账
            return amount * _taxConfig.transferTax / 10000;
        }
    }

    /**
     * @dev 分配税费到税务钱包
     * @param taxAmount 税费金额
     * 注意：只有代币合约可以调用此函数
     */
    function distributeTax(uint256 taxAmount) external override {
        require(msg.sender == address(token), "Only token contract can distribute tax");
        require(taxAmount > 0, "Tax amount must be positive");

        // 将税费从代币合约转移到税务钱包
        require(
            token.transferFrom(msg.sender, _taxConfig.taxWallet, taxAmount),
            "Tax transfer failed"
        );

        emit TaxDistributed(taxAmount, _taxConfig.taxWallet);
    }

    /**
     * @dev 更新税务配置（仅所有者可调用）
     * @param _buyTax 新的买入税率
     * @param _sellTax 新的卖出税率
     * @param _transferTax 新的转账税率
     * @param _taxWallet 新的税务钱包地址
     * @param _taxEnabled 是否启用税费
     */
    function setTaxConfig(
        uint256 _buyTax,
        uint256 _sellTax,
        uint256 _transferTax,
        address _taxWallet,
        bool _taxEnabled
    ) external override onlyAuthorized {
        console.log("Tax Handler setTaxConfig called start:",msg.sender);

        require(_buyTax <= 1000 && _sellTax <= 1000 && _transferTax <= 1000, "Tax too high");
        require(_taxWallet != address(0), "Tax wallet cannot be zero address");
        
        // 更新税务配置
        _taxConfig.buyTax = _buyTax;
        _taxConfig.sellTax = _sellTax;
        _taxConfig.transferTax = _transferTax;
        _taxConfig.taxWallet = _taxWallet;
        _taxConfig.taxEnabled = _taxEnabled;

        emit TaxConfigUpdated(_buyTax, _sellTax, _transferTax, _taxWallet, _taxEnabled);
    }

    /**
     * @dev 设置地址的费用排除状态（仅所有者可调用）
     * @param account 要设置的地址
     * @param excluded 是否排除费用（true为排除，false为不排除）
     */
    function setExcludedFromFee(address account, bool excluded) external override onlyAuthorized {
        _isExcludedFromFee[account] = excluded;
    }

    /**
     * @dev 设置流动性提供者状态（仅所有者可调用）
     * @param account 要设置的地址
     * @param isLp 是否为流动性提供者（true为是，false为否）
     * LP地址自动被排除费用，以支持流动性添加/移除操作
     */
    function setLiquidityProvider(address account, bool isLp) external onlyAuthorized {
        _isLiquidityProvider[account] = isLp;
        // LP自动排除费用，确保流动性操作不受税费影响
        _isExcludedFromFee[account] = isLp;
    }

    /**
     * @dev 检查地址是否被排除费用
     * @param account 要检查的地址
     * @return 如果地址被排除费用则返回true，否则返回false
     */
    function isExcludedFromFee(address account) external view override returns (bool) {
        return _isExcludedFromFee[account];
    }

    /**
     * @dev 检查地址是否为流动性提供者
     * @param account 要检查的地址
     * @return 如果地址是流动性提供者则返回true，否则返回false
     */
    function isLiquidityProvider(address account) external view returns (bool) {
        return _isLiquidityProvider[account];
    }

    /**
     * @dev 应急函数：转移意外发送到此合约的代币（仅所有者可调用）
     * @param tokenAddress 要转移的代币合约地址
     * @param amount 要转移的代币数量
     */
    function emergencyWithdrawToken(address tokenAddress, uint256 amount) external onlyOwner {
        IERC20 tokenToWithdraw = IERC20(tokenAddress);
        require(tokenToWithdraw.transfer(owner(), amount), "Token transfer failed");
    }

    /**
     * @dev 应急函数：转移意外发送到此合约的ETH（仅所有者可调用）
     * @param amount 要转移的ETH数量（以wei为单位）
     */
    function emergencyWithdrawEth(uint256 amount) external onlyOwner {
        payable(owner()).transfer(amount);
    }
    /**
     * @dev 接收ETH的回退函数
     * 允许合约接收ETH，用于处理意外发送的ETH
     */
    receive() external payable {}
    modifier onlyAuthorized() {
        require(authorizedContracts[msg.sender] || msg.sender == owner(), "Not authorized");
        _;
    }
    // 授权合约管理函数
    function authorizeContract(address _contract) external onlyOwner {
        authorizedContracts[_contract] = true;
    }
    // 撤销合约授权管理函数
    function revokeContract(address _contract) external onlyOwner {
        authorizedContracts[_contract] = false;
    }
    
}
